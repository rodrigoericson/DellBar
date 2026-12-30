import Cocoa

func windowInfo(
    id: Int,
    pid: Int,
    layer: Int = 0,
    alpha: Double = 1,
    onScreen: Bool = true,
    title: String? = nil,
    width: Double = 1000,
    height: Double = 700
) -> [String: Any] {
    var info: [String: Any] = [
        kCGWindowNumber as String: id,
        kCGWindowOwnerPID as String: pid,
        kCGWindowLayer as String: layer,
        kCGWindowAlpha as String: alpha,
        kCGWindowIsOnscreen as String: onScreen,
        kCGWindowBounds as String: [
            "X": 50.0,
            "Y": 40.0,
            "Width": width,
            "Height": height
        ]
    ]
    if let title { info[kCGWindowName as String] = title }
    return info
}

let raw: [[String: Any]] = [
    windowInfo(id: 101, pid: 42, title: "DellBar — VS Code", width: 1200, height: 800),
    windowInfo(id: 102, pid: 42, onScreen: false, title: "rover — VS Code", width: 1100),
    windowInfo(id: 102, pid: 42, onScreen: false, title: "rover — VS Code", width: 1100),
    windowInfo(id: 103, pid: 42, layer: 25, title: "Tooltip", width: 300, height: 100),
    windowInfo(id: 104, pid: 42, title: "Tiny", width: 40, height: 40),
    windowInfo(id: 105, pid: 42, alpha: 0, title: "Hidden"),
    windowInfo(id: 106, pid: 42, title: nil),
    windowInfo(id: 201, pid: 99, title: "Other App")
]

let windows = WindowListFilter.eligibleWindows(from: raw, pid: 42, fallbackTitle: "Visual Studio Code")
precondition(windows.map(\.windowID) == [101, 102, 106])
precondition(windows[0].title == "DellBar — VS Code")
precondition(windows[1].title == "rover — VS Code")
precondition(windows[2].title == "Visual Studio Code — 3")
precondition(windows[0].bounds.size == CGSize(width: 1200, height: 800))
precondition(windows[1].isOnScreen == false)
print("Window filtering tests passed: \(windows.count) windows")

precondition(WindowPreviewPolicy.shouldDismissAfterFocus(true))
precondition(!WindowPreviewPolicy.shouldDismissAfterFocus(false))
precondition(WindowPreviewPolicy.focusActivationOptions.isEmpty)
let noActivationOptions = WindowPreviewPolicy.focusActivationOptions
precondition(!noActivationOptions.contains(.activateAllWindows))
precondition(!WindowPreviewPolicy.shouldShowPreview(windowCount: 0))
precondition(!WindowPreviewPolicy.shouldShowPreview(windowCount: 1))
precondition(WindowPreviewPolicy.shouldShowPreview(windowCount: 2))
precondition(WindowPreviewPolicy.shouldShowPreview(windowCount: 5))

let thumb = WindowPreviewPolicy.thumbnailSize(for: CGRect(x: 0, y: 0, width: 1600, height: 1000))
precondition(thumb.width <= 220 && thumb.height <= 136 && thumb.width > 0 && thumb.height > 0)
let narrowThumb = WindowPreviewPolicy.thumbnailSize(for: CGRect(x: 0, y: 0, width: 1, height: 10000))
precondition(narrowThumb.width > 0 && narrowThumb.height > 0)

let target = WindowSnapshot(
    windowID: 102,
    ownerPID: 42,
    title: "rover — VS Code",
    bounds: CGRect(x: 500, y: 80, width: 1000, height: 700),
    layer: 0,
    isOnScreen: true,
    alpha: 1
)
let matchedIndex = WindowPreviewPolicy.bestMatchingAXIndex(target: target, candidates: [
    (title: "DellBar — VS Code", frame: CGRect(x: 0, y: 80, width: 1000, height: 700)),
    (title: "rover — VS Code", frame: CGRect(x: 500, y: 80, width: 1000, height: 700))
])
precondition(matchedIndex == 1)
let noMatch = WindowPreviewPolicy.bestMatchingAXIndex(target: target, candidates: [
    (title: "Other", frame: CGRect(x: 0, y: 0, width: 100, height: 100))
])
precondition(noMatch == nil)
precondition(WindowPreviewInteraction.cardHitTest(point: CGPoint(x: 10, y: 10), bounds: CGRect(x: 0, y: 0, width: 100, height: 100)))
precondition(!WindowPreviewInteraction.cardHitTest(point: CGPoint(x: 101, y: 10), bounds: CGRect(x: 0, y: 0, width: 100, height: 100)))
let secondCardFrame = CGRect(x: 246, y: 0, width: 236, height: 176)
let secondCardLocalPoint = CGPoint(x: 118, y: 88)
precondition(WindowPreviewInteraction.cardHitTest(point: secondCardLocalPoint, bounds: CGRect(origin: .zero, size: secondCardFrame.size)))
precondition(!WindowPreviewInteraction.cardHitTest(point: CGPoint(x: 237, y: 88), bounds: CGRect(origin: .zero, size: secondCardFrame.size)))
let secondCardPoint = WindowPreviewInteraction.cardPoint(CGPoint(x: 350, y: 88), in: secondCardFrame)
precondition(secondCardPoint == CGPoint(x: 104, y: 88))
precondition(WindowPreviewInteraction.cardHitTest(point: secondCardPoint, bounds: CGRect(origin: .zero, size: secondCardFrame.size)))
print("Window preview policy tests passed")
