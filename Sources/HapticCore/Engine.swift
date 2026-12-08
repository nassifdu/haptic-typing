import Foundation

/// Plays keystrokes on its own queue, so a 4 ms motor call never holds up typing or the interface.
public final class Engine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "haptic.engine", qos: .userInteractive)
    private let output: HapticOutput
    private var planner = Planner()
    private var preset: Preset
    private var settings = FeelSettings()
    private var generation = 0
    private var demo = 0
    private var working: Bool?
    private var timers: [Int: DispatchSourceTimer] = [:]
    private var nextTimer = 0

    /// Called on the main queue when the trackpad starts or stops responding.
    public var onStatus: ((Bool) -> Void)?
    /// Called on the main queue as the demo presses and releases keys.
    public var onDemoKey: ((_ keyCode: Int, _ isDown: Bool) -> Void)?

    public init(output: HapticOutput = Motor(), preset: Preset = Library.standard) {
        self.output = output
        self.preset = preset
    }

    public func configure(preset: Preset, settings: FeelSettings) {
        queue.async {
            self.preset = preset
            self.settings = settings
        }
    }

    public func handle(_ event: KeyEvent) {
        queue.async {
            // Real typing takes over from a running demo. Letting go of the key that started it doesn't.
            if event.phase == .press { self.demo += 1 }
            // A late tap feels worse than a missing one.
            guard ProcessInfo.processInfo.systemUptime - event.time < 0.08 else { return }
            self.perform(event)
        }
    }

    /// Types "tap tap" and Return, so a preset can be felt without touching the keyboard.
    public func playDemo(after delay: Double = 0) {
        queue.async {
            self.demo += 1
            let id = self.demo
            let start = DispatchTime.now() + delay
            for (offset, code, phase) in Self.phrase {
                self.schedule(start + offset) {
                    // Keys already lit still have to go dark when typing interrupts.
                    let callback = self.onDemoKey
                    if id == self.demo || phase == .release { DispatchQueue.main.async { callback?(code, phase == .press) } }
                    if id == self.demo { self.perform(KeyEvent(.from(keyCode: code), phase)) }
                }
            }
        }
    }

    /// Seconds from the start, key code, and what it does.
    public static let phrase: [(Double, Int, KeyEvent.Phase)] = {
        let keys: [(Int, Double)] = [(17, 0.15), (0, 0.14), (35, 0.15), (49, 0.2), (17, 0.14), (0, 0.13), (35, 0.22), (36, 0)]
        var t = 0.0
        var out: [(Double, Int, KeyEvent.Phase)] = []
        for (code, gap) in keys {
            out.append((t, code, .press))
            out.append((t + 0.085, code, .release))
            t += gap
        }
        return out
    }()

    /// Looks for a trackpad without playing anything, and reports through `onStatus`.
    public func check() { queue.async { self.report(self.output.open()) } }

    /// Reopens the trackpad, after waking from sleep for example.
    public func reconnect() { queue.async { self.output.reset() } }

    /// Waits until everything already queued has run.
    public func flush() { queue.sync {} }

    private func perform(_ event: KeyEvent) {
        let plan = planner.plan(event, preset: preset, settings: settings)
        guard !plan.isEmpty else { return }
        // A new tap cuts off the tail of the last pattern, so fast typing stays clear instead of smearing. The lighter
        // tap of a key coming up doesn't.
        if event.phase != .release || settings.direction == .up { generation += 1 }
        let current = generation
        let start = DispatchTime.now()
        for step in plan {
            if step.pulse.at <= 0 {
                send(step)
            } else {
                schedule(start + step.pulse.at / 1000) {
                    if current == self.generation { self.send(step) }
                }
            }
        }
    }

    /// Strict timers land within about 0.1 ms. `asyncAfter` may run 10% late, enough to smear a pattern or break up a beep.
    private func schedule(_ time: DispatchTime, _ work: @escaping () -> Void) {
        let id = nextTimer
        nextTimer += 1
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: time, leeway: .nanoseconds(0))
        timer.setEventHandler { [weak self] in
            self?.timers.removeValue(forKey: id)?.cancel()
            work()
        }
        timers[id] = timer
        timer.resume()
    }

    private func send(_ step: PlannedPulse) {
        report(output.play(step.pulse, strength: step.strength))
    }

    private func report(_ ok: Bool) {
        guard ok != working else { return }
        working = ok
        let callback = onStatus
        DispatchQueue.main.async { callback?(ok) }
    }
}
