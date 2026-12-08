import Foundation

public struct Preset: Identifiable, Sendable {
    public enum Family: String, CaseIterable, Sendable {
        case keyboards = "Keyboards"
        case materials = "Materials"
        case rhythm = "Rhythm"
        case reactive = "Reactive"
        case beeps = "Boops and beeps"
        case tunes = "Tunes"
    }

    public var id: String
    public var name: String
    /// An SF Symbol available since macOS 14.
    public var symbol: String
    public var family: Family
    public var blurb: String
    public var stroke: Keystroke
    /// Keys with a feel of their own.
    public var overrides: [KeyGroup: Keystroke]
    /// Several versions of an ordinary key, usually different pitches, and how one is picked.
    public var voices: Voices?
    public var dynamics: Dynamics
    /// How much strength drifts from key to key, as a fraction.
    public var variation: Double

    public var allPulses: [Pulse] {
        allStrokes.flatMap { $0.press + $0.release }
    }

    public var allStrokes: [Keystroke] { [stroke] + overrides.values + (voices?.strokes ?? []) }

    /// What a key plays before the key direction is applied. `voice` is the pick for presets that choose as you type.
    public func stroke(for key: KeyInfo, voice: Int = 0) -> Keystroke {
        if let own = overrides[key.group] { return own }
        if let voices, key.group == .leftLetter || key.group == .rightLetter { return voices.strokes[voice % voices.strokes.count] }
        return stroke
    }
}

public struct Voices: Sendable {
    public enum Pick: Sendable {
        /// Low notes on the left, high on the right.
        case column
        /// One version for each row and column, like a phone keypad.
        case grid
        /// Up the list through each word, then back down.
        case climb
        case random
    }
    public var strokes: [Keystroke]
    public var pick: Pick

    /// `step` counts letters since the word began, `random` is 0..<1.
    public func index(for key: KeyInfo, step: Int, random: Double) -> Int {
        switch pick {
        case .column: return max(0, min(strokes.count - 1, key.column - 1))
        case .grid: return (min(3, key.row) * 4 + key.column % 4) % strokes.count
        case .climb:
            let turn = max(1, 2 * (strokes.count - 1)), place = step % turn
            return place < strokes.count ? place : turn - place
        case .random: return min(strokes.count - 1, Int(random * Double(strokes.count)))
        }
    }
}
