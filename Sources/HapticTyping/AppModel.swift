import AppKit
import HapticCore
import Observation
import ServiceManagement

@MainActor @Observable
final class AppModel {
    var enabled: Bool { didSet { store.set(enabled, forKey: "enabled"); gate.isOpen = enabled } }
    private(set) var presetID: String { didSet { store.set(presetID, forKey: "preset"); apply() } }
    var settings: FeelSettings { didSet { save(); apply() } }
    private(set) var listening = false
    private(set) var trackpadWorks = true
    /// Keys held down in the app's window, by typing, clicking or the demo.
    private(set) var pressed: Set<Int> = []
    /// The key whose wave is on the drawn trackpad.
    private(set) var lastKey = 0

    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private let engine = Engine()
    @ObservationIgnored private let gate = Gate()
    @ObservationIgnored private var listener: KeyListener!
    @ObservationIgnored private var hotKeys: HotKeys?
    @ObservationIgnored private var permissionTimer: Timer?

    var preset: Preset { Library.preset(presetID) ?? Library.standard }

    init() {
        enabled = store.object(forKey: "enabled") as? Bool ?? true
        presetID = store.string(forKey: "preset").flatMap(Library.preset)?.id ?? Library.standard.id
        var s = FeelSettings()
        s.strength = store.object(forKey: "strength") as? Double ?? s.strength
        s.direction = store.string(forKey: "direction").flatMap(Direction.init) ?? s.direction
        s.modifiers = store.object(forKey: "modifiers") as? Bool ?? s.modifiers
        s.holds = store.object(forKey: "holds") as? Bool ?? s.holds
        settings = s
        gate.isOpen = enabled

        listener = KeyListener { [engine, gate] event in
            if gate.isOpen { engine.handle(event) }
        }
        engine.onDemoKey = { [weak self] code, isDown in MainActor.assumeIsolated { self?.show(code, isDown) } }
        engine.onStatus = { [weak self] ok in MainActor.assumeIsolated { self?.trackpadWorks = ok } }
    }

    func start() {
        apply()
        engine.check()
        listener.startLocal { [weak self] event, isDown in
            MainActor.assumeIsolated { self?.typed(event, isDown) ?? false }
        }
        tryListening()
        if !listening {
            permissionTimer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tryListening() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [engine] _ in
            engine.reconnect()
            engine.check()
        }

        let keys = HotKeys()
        keys.add(124) { [weak self] in MainActor.assumeIsolated { self?.step(1) } }
        keys.add(123) { [weak self] in MainActor.assumeIsolated { self?.step(-1) } }
        keys.add(4) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.enabled.toggle()
                HUD.show(self.enabled ? "Haptics on" : "Haptics off", self.preset.name, symbol: self.preset.symbol)
            }
        }
        hotKeys = keys
    }

    // MARK: Permission

    private func tryListening() {
        guard KeyListener.isAllowed, listener.start() else { return }
        listening = true
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    func requestPermission() {
        KeyListener.requestAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
            if error == nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
    }

    // MARK: Presets

    func select(_ id: String, demo: Bool = true) {
        guard id != presetID, Library.preset(id) != nil else { return }
        presetID = id
        if demo { engine.playDemo(after: 0.12) }
    }

    func playDemo() { engine.playDemo() }

    func step(_ direction: Int, hud: Bool = true) {
        let all = Library.presets
        let here = all.firstIndex { $0.id == presetID } ?? 0
        select(all[(here + direction + all.count) % all.count].id)
        if hud { HUD.show(preset.name, preset.blurb, symbol: preset.symbol) }
    }

    // MARK: The drawn keyboard

    /// Clicking a key on screen.
    func tap(_ code: Int, _ isDown: Bool) {
        guard isDown != pressed.contains(code) else { return }
        show(code, isDown)
        engine.handle(KeyEvent(.from(keyCode: code), isDown ? .press : .release))
    }

    func releaseAll() { pressed.removeAll() }

    private func show(_ code: Int, _ isDown: Bool) {
        if isDown {
            pressed.insert(code)
            lastKey = code
        } else {
            pressed.remove(code)
        }
    }

    /// Typing in the window is for feeling, so letters don't also search the list or press buttons.
    private func typed(_ event: NSEvent, _ isDown: Bool) -> Bool {
        guard event.window?.identifier == AppDelegate.presetsWindow else { return false }
        let code = Int(event.keyCode)
        if event.modifierFlags.isDisjoint(with: [.command, .control]) || event.type != .keyDown { show(code, isDown) }
        guard event.type == .keyDown, event.modifierFlags.isDisjoint(with: [.command, .control]) else { return false }
        let moves: Set<Int> = [48, 53, 115, 116, 119, 121, 123, 124, 125, 126]   // Tab, Escape, paging, arrows
        let activates: Set<Int> = [36, 49]
        if moves.contains(code) || (activates.contains(code) && NSApp.isFullKeyboardAccessEnabled) { return false }
        return true
    }

    // MARK: Settings

    var opensAtLogin: Bool {
        get { access(keyPath: \.opensAtLogin); return SMAppService.mainApp.status == .enabled }
        set {
            withMutation(keyPath: \.opensAtLogin) {
                if newValue { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
            }
        }
    }

    private func apply() { engine.configure(preset: preset, settings: settings) }

    private func save() {
        store.set(settings.strength, forKey: "strength")
        store.set(settings.direction.rawValue, forKey: "direction")
        store.set(settings.modifiers, forKey: "modifiers")
        store.set(settings.holds, forKey: "holds")
    }
}

/// The on/off switch, readable from the keyboard thread.
private final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var value = true
    var isOpen: Bool {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}
