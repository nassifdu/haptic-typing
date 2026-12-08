import Foundation

public struct FeelSettings: Equatable, Sendable {
    public var strength = 1.0
    public var direction = Direction.both
    public var modifiers = true
    /// Keep tapping while a key is held down.
    public var holds = false
    public init() {}
}

public struct PlannedPulse: Equatable, Sendable {
    public var pulse: Pulse
    public var strength: Double
}

/// Turns key events into motor pulses. Holds the little memory that speed-, word- and pitch-based presets need.
public struct Planner {
    private struct Press { var voice: Int, dynamics: Double }

    private var lastPress: TimeInterval?
    private var interval = 0.4
    private var atWordStart = true
    private var step = 0
    /// Keys that are down now, so each one comes up the way it went down.
    private var down: [KeyInfo: Press] = [:]

    public init() {}

    public mutating func plan(_ event: KeyEvent, preset: Preset, settings: FeelSettings,
                              random: Double = .random(in: -1...1)) -> [PlannedPulse] {
        let key = event.key
        let press = event.phase == .press ? begin(event, preset, random) : down[key] ?? Press(voice: 0, dynamics: 1)
        if event.phase == .release { down[key] = nil }

        if key.group == .modifier && !settings.modifiers { return [] }
        if event.phase == .hold && !settings.holds { return [] }

        var s = settings.strength * press.dynamics * (1 + preset.variation * random)
        if preset.overrides[key.group] == nil { s *= key.group.weight }

        let pulses: [Pulse]
        let stroke = preset.stroke(for: key, voice: press.voice)
        switch event.phase {
        case .press: pulses = stroke.played(settings.direction).press
        case .release: pulses = stroke.played(settings.direction).release
        // A held key hasn't come up yet, so it repeats its tap whichever direction is chosen.
        case .hold: pulses = stroke.played(.down).press; s *= 0.6
        }
        return pulses.map { PlannedPulse(pulse: $0, strength: min($0.maxStrength, max(0, s))) }
    }

    private mutating func begin(_ event: KeyEvent, _ preset: Preset, _ random: Double) -> Press {
        let key = event.key
        let wordStart = atWordStart || (lastPress.map { event.time - $0 > 1.5 } ?? true)
        if key.group != .modifier {
            if let lastPress { interval = interval * 0.7 + min(0.6, max(0.03, event.time - lastPress)) * 0.3 }
            lastPress = event.time
            atWordStart = key.group == .space || key.group == .enter
            step = wordStart ? 0 : step + 1
        }
        let press = Press(voice: preset.voices?.index(for: key, step: step, random: (random + 1) / 2) ?? 0,
                          dynamics: preset.dynamics.multiplier(interval: interval))
        if down.count > 20 { down.removeAll() }   // releases lost to a password field or sleep
        down[key] = press
        return press
    }
}

public enum Dynamics: Sendable {
    case steady
    /// Harder the faster you type.
    case momentum
    /// Softer the faster you type.
    case calming

    func multiplier(interval: TimeInterval) -> Double {
        // 0 at a slow 400 ms between keys, 1 at a fast 90 ms.
        let speed = max(0, min(1, (0.4 - interval) / 0.31))
        switch self {
        case .steady: return 1
        case .momentum: return 0.65 + 0.8 * speed
        case .calming: return 1.3 - 0.75 * speed
        }
    }
}
