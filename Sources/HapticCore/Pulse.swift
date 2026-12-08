import Foundation

/// What the trackpad can physically be asked to do, and how far this app will push it.
public enum Limits {
    /// The framework raises any non-zero thump below 14 to 14, so softer feels have to use tones.
    public static let minThump = 14.0
    /// Apple's own hardest click (a firm Force click) is 48 × 1.3 ≈ 62. The framework allows 70; we stop at Apple's level.
    public static let maxThump = 62.0
    public static let thumpLength = 4.0...8.0
    /// Combined strength of tones sounding at the same moment. 1 is the motor's normal maximum.
    public static let maxToneSum = 1.0
    /// Low tones move the glass much further, so they stop earlier.
    public static let maxLowToneSum = 0.6
    public static let lowHz = 300.0
    /// The motor's clock: durations and wave periods are whole numbers of these.
    public static let ticksPerMS = 24.0
    /// Durations are sent as one byte of 1/24 ms steps.
    public static let maxToneLength = 255.0 / 24.0
    /// Wave periods are one byte of the same steps, so nothing lower than this can be played.
    public static let minHz = 24_000.0 / 256.0
    public static let maxTones = 5
}

public struct Tone: Hashable, Sendable {
    public enum Shape: String, Sendable { case sine = "Sine", square = "Square", saw = "Sawtooth" }
    public var shape: Shape
    public var hz: Double
    public var amp: Double
    public var ms: Double
    public var delay: Double
}

/// One command to the motor: an optional bell-shaped thump with optional tones on top.
public struct Pulse: Hashable, Sendable {
    /// 0 for none, otherwise `Limits.minThump...Limits.maxThump`.
    public var thump: Double
    public var thumpMS: Double
    public var tones: [Tone]
    /// Milliseconds after the key event.
    public var at: Double

    /// The strongest moment, counting only tones that overlap.
    public var toneSum: Double { Self.peak(tones) }
    public var lowToneSum: Double { Self.peak(tones.filter { $0.hz < Limits.lowHz }) }
    private static func peak(_ tones: [Tone]) -> Double {
        tones.map { t in tones.filter { $0.delay <= t.delay && t.delay < $0.delay + $0.ms - 0.001 }.reduce(0) { $0 + $1.amp } }.max() ?? 0
    }
    public var length: Double { max(thump > 0 ? thumpMS : 0, tones.map { $0.delay + $0.ms }.max() ?? 0) }

    /// The largest multiplier that keeps this pulse inside the limits.
    public var maxStrength: Double {
        var limit = 2.0
        if thump > 0 { limit = min(limit, Limits.maxThump / thump) }
        if toneSum > 0 { limit = min(limit, Limits.maxToneSum / toneSum) }
        if lowToneSum > 0 { limit = min(limit, Limits.maxLowToneSum / lowToneSum) }
        return limit
    }

    /// Displacement at `t` ms into the pulse, roughly -1...1. Only for drawing.
    public func sample(_ t: Double) -> Double {
        var v = 0.0
        if thump > 0, t >= 0, t <= thumpMS {
            let x = (t - thumpMS / 2) / (thumpMS / 5)
            v += thump / Limits.maxThump * exp(-x * x / 2)
        }
        for tone in tones where t >= tone.delay && t <= tone.delay + tone.ms {
            let phase = ((t - tone.delay) * tone.hz / 1000).truncatingRemainder(dividingBy: 1)
            let wave: Double
            switch tone.shape {
            case .sine: wave = sin(phase * 2 * .pi)
            case .square: wave = phase < 0.5 ? 1 : -1
            case .saw: wave = 2 * phase - 1
            }
            v += wave * tone.amp / 0.8
        }
        return max(-1, min(1, v))
    }
}

/// What one key does on its way down and on its way up.
public struct Keystroke: Hashable, Sendable {
    public var press: [Pulse]
    public var release: [Pulse]
    public init(press: [Pulse], release: [Pulse] = []) {
        self.press = press
        self.release = release
    }

    public var isSilent: Bool { press.isEmpty && release.isEmpty }

    /// This keystroke played on the way down, on the way up, or both. Every preset answers to all three: a missing
    /// half is made from the other one, softer, and a single tap is always the half with the most character.
    public func played(_ direction: Direction) -> Keystroke {
        let main = Self.weight(release) > Self.weight(press) ? release : press
        switch direction {
        case .down: return Keystroke(press: main)
        case .up: return Keystroke(press: [], release: main)
        case .both: return Keystroke(press: press.isEmpty ? Self.soften(release) : press,
                                     release: release.isEmpty ? Self.soften(press) : release)
        }
    }

    private static func weight(_ pulse: Pulse) -> Double { pulse.thump / Limits.maxThump + pulse.toneSum }
    private static func weight(_ pulses: [Pulse]) -> Double { pulses.map(weight).max() ?? 0 }

    private static func soften(_ pulses: [Pulse]) -> [Pulse] {
        guard var pulse = pulses.max(by: { weight($0) < weight($1) }) else { return [] }
        pulse.at = 0
        if pulse.thump > 0 {
            pulse.thump = max(Limits.minThump, pulse.thump * 0.6)
            pulse.thumpMS = max(Limits.thumpLength.lowerBound, pulse.thumpMS - 1)
        }
        for i in pulse.tones.indices { pulse.tones[i].amp *= 0.5 }
        return [pulse]
    }
}

public enum Direction: String, CaseIterable, Sendable { case down, both, up }
