import Cocoa

enum StartKey: String {
    case command, control
    var title: String { self == .control ? "⌃ Control" : "⌘ Command" }
    var flag: CGEventFlags { self == .control ? .maskControl : .maskCommand }
    var opposite: StartKey { self == .control ? .command : .control }

    // USB keyboard usage page, left GUI (Windows) mapped to left Control.
    static func configured() -> StartKey {
        if let raw = prefs.string(forKey:"startKey"), let value = StartKey(rawValue:raw) { return value }
        let ids = CFPreferencesCopyKeyList(kCFPreferencesAnyApplication,kCFPreferencesCurrentUser,kCFPreferencesCurrentHost) as? [String] ?? []
        for id in ids where id.hasPrefix("com.apple.keyboard.modifiermapping.") {
            let rows = CFPreferencesCopyValue(id as CFString,kCFPreferencesAnyApplication,kCFPreferencesCurrentUser,kCFPreferencesCurrentHost) as? [[String:NSNumber]] ?? []
            if rows.contains(where: { $0["HIDKeyboardModifierMappingSrc"]?.uint64Value == 0x7000000e3 && $0["HIDKeyboardModifierMappingDst"]?.uint64Value == 0x7000000e0 }) { return .control }
        }
        return .command
    }
}

// One candidate per physical modifier press. Any chord cancels it until release.
struct CommandTap {
    let target: StartKey
    init(target: StartKey = .command) { self.target = target }
    private var candidate: (key: Int64, time: UInt64)?
    private var held = false

    mutating func cancel() { candidate = nil }

    mutating func change(key: Int64, flags: CGEventFlags, time: UInt64,
                         mouseHeld: Bool = false) -> Bool {
        let wasHeld = held
        held = flags.contains(target.flag)
        let previous = candidate
        candidate = nil
        let other: CGEventFlags = [.maskShift, target.opposite.flag, .maskAlternate, .maskSecondaryFn]
        guard [54,55,59,62].contains(key), flags.intersection(other).isEmpty, !mouseHeld else {
            return false
        }
        if held {
            if !wasHeld { candidate = (key, time) }
            return false
        }
        guard wasHeld, let start = previous, start.key == key, time >= start.time else { return false }
        return time - start.time < 650_000_000
    }
}

final class Shortcut {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retry: Timer?
    private var action: (() -> Void)?
    private var state = CommandTap(target: StartKey.configured())
    var target: StartKey { state.target }
    func switchKey() {
        let next = target.opposite
        prefs.set(next.rawValue, forKey:"startKey")
        state = CommandTap(target:next)
    }
    var active: Bool { tap != nil }

    func start(_ action: @escaping () -> Void) {
        self.action = action
        if !prefs.bool(forKey: "disableCommandTap") { enable() }
    }

    func enable() {
        guard !active else { return }
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        connect()
        if !active && retry == nil {
            retry = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                self?.connect()
            }
        }
    }

    func stop() {
        retry?.invalidate()
        retry = nil
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        state = CommandTap(target:target)
    }

    private func connect() {
        guard !active, CGPreflightListenEventAccess() else { return }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown,
                                    .otherMouseDown, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .listenOnly, eventsOfInterest: mask, callback: { _, type, event, info in
                if let info {
                    let observer = Unmanaged<Shortcut>.fromOpaque(info).takeUnretainedValue()
                    observer.receive(type, event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let runSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else { return }
        source = runSource
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), runSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        retry?.invalidate()
        retry = nil
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            state = CommandTap(target:target)
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .flagsChanged:
            if state.change(key: event.getIntegerValueField(.keyboardEventKeycode),
                            flags: event.flags, time: event.timestamp,
                            mouseHeld: NSEvent.pressedMouseButtons != 0) {
                DispatchQueue.main.async { [weak self] in self?.action?() }
            }
        default:
            // Only the presence of another event matters. Never inspect typed keys.
            state.cancel()
        }
    }
}
