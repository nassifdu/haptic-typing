import AppKit
import HapticCore

/// Watches the keyboard without being able to change or block it. Only a key's place on the keyboard is used, to pick
/// its feel, and nothing is stored. macOS hides password fields from listeners like this one.
final class KeyListener {
    private let handler: (KeyEvent) -> Void
    private var tap: CFMachPort?
    private var localMonitor: Any?

    init(handler: @escaping (KeyEvent) -> Void) { self.handler = handler }

    var isListening: Bool { tap != nil }

    static var isAllowed: Bool { CGPreflightListenEventAccess() }
    static func requestAccess() { CGRequestListenEventAccess() }

    /// Haptics inside this app's own window, which needs no permission. Steps aside once the real listener runs.
    /// `observe` sees every key typed into the app, and returns true to keep it from doing anything else.
    func startLocal(observe: @escaping (_ event: NSEvent, _ isDown: Bool) -> Bool) {
        guard localMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            if let self, self.tap == nil, let cg = event.cgEvent { self.forward(cg.type, cg) }
            let isDown = event.type == .keyDown
                || event.type == .flagsChanged && Self.isDown(Int(event.keyCode), UInt64(event.modifierFlags.rawValue))
            return observe(event, isDown) ? nil : event
        }
    }

    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
            callback: { _, type, event, info in
                let me = Unmanaged<KeyListener>.fromOpaque(info!).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else {
                    me.forward(type, event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        // A thread of its own, so a busy interface can't delay a keystroke.
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.name = "haptic.keys"
        thread.start()
        return true
    }

    private func forward(_ type: CGEventType, _ event: CGEvent) {
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        // Leave out this app's own shortcuts.
        if type != .flagsChanged, event.flags.isSuperset(of: [.maskControl, .maskAlternate, .maskCommand]) { return }
        let phase: KeyEvent.Phase
        switch type {
        case .keyDown: phase = event.getIntegerValueField(.keyboardEventAutorepeat) != 0 ? .hold : .press
        case .keyUp: phase = .release
        case .flagsChanged: phase = Self.isDown(code, event.flags.rawValue) ? .press : .release
        default: return
        }
        handler(KeyEvent(KeyInfo.from(keyCode: code), phase))
    }

    /// Left and right modifiers have separate bits, so holding one Shift doesn't hide the other.
    private static func isDown(_ code: Int, _ flags: UInt64) -> Bool {
        let bits: [Int: UInt64] = [59: 0x1, 56: 0x2, 60: 0x4, 55: 0x8, 54: 0x10, 58: 0x20, 61: 0x40, 62: 0x2000,
                                   63: CGEventFlags.maskSecondaryFn.rawValue]
        // Caps Lock reports a toggle, not a hold: every change is a press.
        return bits[code].map { flags & $0 != 0 } ?? true
    }
}
