import Cocoa
let prefs = UserDefaults.standard
var state = CommandTap()
func event(_ key: Int64, _ flags: CGEventFlags, _ time: UInt64, mouse: Bool = false) -> Bool {
    state.change(key: key, flags: flags, time: time, mouseHeld: mouse)
}
for key: Int64 in [55,54] {
    for t: UInt64 in [5_000_000, 120_000_000, 600_000_000, 900_000_000] {
        precondition(!event(key, .maskCommand, 0))
        precondition(event(key, [], t) == (t < 650_000_000))
    }
}
precondition(!event(55,.maskCommand,0))
state.cancel()
precondition(!event(55,[],100))
precondition(!event(55,.maskCommand,0))
precondition(!event(56,[.maskCommand,.maskShift],10))
precondition(!event(56,.maskCommand,20))
precondition(!event(55,[],30))
precondition(!event(55,.maskCommand,0,mouse:true))
precondition(!event(55,[],30))
precondition(!event(55,[],40))
print("OK: Command esquerdo e direito, toque rápido, longo, combinação, mouse e soltura isolada")
for key: Int64 in [59,62] {
    state = CommandTap(target:.control)
    precondition(!event(key,.maskControl,0))
    precondition(event(key,[],90_000_000))
    precondition(!event(key,.maskControl,0))
    state.cancel()
    precondition(!event(key,[],90_000_000))
    precondition(!event(55,.maskCommand,0))
    precondition(!event(55,[],90_000_000))
}
print("Control OK. Seleção local: " + StartKey.configured().title)

precondition(RunningIndicatorPolicy.style(running: false, selected: false) == nil)
let idleIndicator = RunningIndicatorPolicy.style(running: true, selected: false)
precondition(idleIndicator?.diameter == 5)
precondition(idleIndicator?.isActive == false)
let activeIndicator = RunningIndicatorPolicy.style(running: true, selected: true)
precondition(activeIndicator?.diameter == 7)
precondition(activeIndicator?.isActive == true)
let indicatorFrame = RunningIndicatorPolicy.frame(for: activeIndicator!, width: 40)
precondition(indicatorFrame.maxX == 37)
precondition(indicatorFrame.maxY == 34)
print("Running indicator policy OK")
