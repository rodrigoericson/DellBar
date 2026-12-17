import Cocoa
import ScreenCaptureKit
import ApplicationServices

struct WindowSnapshot: Equatable {
    let windowID: CGWindowID
    let ownerPID: pid_t
    let title: String
    let bounds: CGRect
    let layer: Int
    let isOnScreen: Bool
    let alpha: Double
}

enum WindowListFilter {
    static func displayTitle(for rawTitle: String?, fallbackTitle: String, index: Int, total: Int) -> String {
        let trimmed = (rawTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return total > 1 ? "\(fallbackTitle) — \(index + 1)" : fallbackTitle
    }

    private static func parseBounds(_ raw: Any?) -> CGRect? {
        guard let dict = raw as? [String: Any] else { return nil }
        if let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) {
            return rect
        }
        guard let x = (dict["X"] as? NSNumber)?.doubleValue,
              let y = (dict["Y"] as? NSNumber)?.doubleValue,
              let w = (dict["Width"] as? NSNumber)?.doubleValue,
              let h = (dict["Height"] as? NSNumber)?.doubleValue else {
            return nil
        }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    static func eligibleWindows(from rawInfo: [[String: Any]], pid: pid_t, fallbackTitle: String) -> [WindowSnapshot] {
        struct RawCandidate {
            let windowID: CGWindowID
            let ownerPID: pid_t
            let rawTitle: String?
            let bounds: CGRect
            let layer: Int
            let isOnScreen: Bool
            let alpha: Double
        }

        var seen = Set<CGWindowID>()
        var filtered: [RawCandidate] = []

        for item in rawInfo {
            guard let number = (item[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let owner = (item[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  owner == pid,
                  let bounds = parseBounds(item[kCGWindowBounds as String]),
                  bounds.width >= 80,
                  bounds.height >= 60 else {
                continue
            }
            let layer = (item[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (item[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            guard layer == 0, alpha > 0.01 else { continue }
            let windowID = CGWindowID(number)
            guard seen.insert(windowID).inserted else { continue }
            let isOnScreen = (item[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
            let rawTitle = item[kCGWindowName as String] as? String
            filtered.append(RawCandidate(
                windowID: windowID,
                ownerPID: owner,
                rawTitle: rawTitle,
                bounds: bounds,
                layer: layer,
                isOnScreen: isOnScreen,
                alpha: alpha
            ))
        }

        let total = filtered.count
        return filtered.enumerated().map { index, item in
            WindowSnapshot(
                windowID: item.windowID,
                ownerPID: item.ownerPID,
                title: displayTitle(for: item.rawTitle, fallbackTitle: fallbackTitle, index: index, total: total),
                bounds: item.bounds,
                layer: item.layer,
                isOnScreen: item.isOnScreen,
                alpha: item.alpha
            )
        }
    }
}

enum WindowPreviewPolicy {
    static func shouldShowPreview(windowCount: Int) -> Bool {
        windowCount >= 2
    }

    static func thumbnailSize(for bounds: CGRect, maxSize: CGSize = CGSize(width: 220, height: 136)) -> CGSize {
        let sourceWidth = max(bounds.width, 1)
        let sourceHeight = max(bounds.height, 1)
        let scale = min(maxSize.width / sourceWidth, maxSize.height / sourceHeight)
        return CGSize(width: max(1, sourceWidth * scale), height: max(1, sourceHeight * scale))
    }

    static func bestMatchingAXIndex(
        target: WindowSnapshot,
        candidates: [(title: String?, frame: CGRect?)]
    ) -> Int? {
        guard !candidates.isEmpty else { return nil }
        let targetTitle = target.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var best: (index: Int, score: Double)?
        for (index, candidate) in candidates.enumerated() {
            let title = candidate.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let titleMatch = !targetTitle.isEmpty && !title.isEmpty && title == targetTitle
            let distance = candidate.frame.map { frameDistance($0, target.bounds) } ?? .infinity
            guard titleMatch || distance < 120 else { continue }
            let score = (titleMatch ? 10_000.0 : 0) - distance
            if best == nil || score > best!.score {
                best = (index, score)
            }
        }
        return best?.index
    }

    private static func frameDistance(_ lhs: CGRect, _ rhs: CGRect) -> Double {
        abs(lhs.midX - rhs.midX) + abs(lhs.midY - rhs.midY)
            + abs(lhs.width - rhs.width) + abs(lhs.height - rhs.height)
    }
}

enum WindowPreviewInteraction {
    static func cardHitTest(point: CGPoint, bounds: CGRect) -> Bool {
        bounds.contains(point)
    }
}

enum WindowSystemBridge {
    static func windows(for app: NSRunningApplication) -> [WindowSnapshot] {
        let info = (CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        return WindowListFilter.eligibleWindows(from: info, pid: app.processIdentifier, fallbackTitle: app.localizedName ?? "Aplicativo")
    }

    static func hasScreenCaptureAccess() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func requestScreenCaptureAccess() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func captureThumbnails(
        for windows: [WindowSnapshot],
        maxSize: CGSize,
        completion: @escaping ([CGWindowID: NSImage]) -> Void
    ) {
        guard hasScreenCaptureAccess() else {
            DispatchQueue.main.async { completion([:]) }
            return
        }
        Task {
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else {
                await MainActor.run { completion([:]) }
                return
            }
            var images: [CGWindowID: NSImage] = [:]
            for snapshot in windows {
                guard let window = content.windows.first(where: { $0.windowID == snapshot.windowID }) else { continue }
                let configuration = SCStreamConfiguration()
                let size = WindowPreviewPolicy.thumbnailSize(for: snapshot.bounds, maxSize: maxSize)
                configuration.width = max(1, Int(size.width))
                configuration.height = max(1, Int(size.height))
                configuration.showsCursor = false
                if let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration) {
                    images[snapshot.windowID] = NSImage(cgImage: image, size: size)
                }
            }
            let completedImages = images
            await MainActor.run { completion(completedImages) }
        }
    }

    static func focus(_ snapshot: WindowSnapshot, app: NSRunningApplication) -> Bool {
        app.unhide()
        _ = app.activate(options: [.activateAllWindows])
        guard AXIsProcessTrusted() else { return false }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return false }
        let candidates: [(title: String?, frame: CGRect?)] = elements.map { element in
            var titleValue: CFTypeRef?
            var posValue: CFTypeRef?
            var sizeValue: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleValue)
            _ = AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue)
            _ = AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue)
            var origin = CGPoint.zero
            var size = CGSize.zero
            let frame: CGRect?
            if let posValue, let sizeValue,
               AXValueGetValue(posValue as! AXValue, .cgPoint, &origin),
               AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) {
                frame = CGRect(origin: origin, size: size)
            } else {
                frame = nil
            }
            return (titleValue as? String, frame)
        }
        guard let index = WindowPreviewPolicy.bestMatchingAXIndex(target: snapshot, candidates: candidates) else { return false }
        let element = elements[index]
        var minimized: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXMinimizedAttribute as CFString, &minimized) == .success,
           (minimized as? Bool) == true {
            _ = AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, false as CFTypeRef)
        }
        _ = AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, true as CFTypeRef)
        return AXUIElementPerformAction(element, kAXRaiseAction as CFString) == .success
    }
}
