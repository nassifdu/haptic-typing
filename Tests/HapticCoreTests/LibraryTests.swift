import AppKit
import Testing
@testable import HapticCore

@Suite struct LibraryTests {
    @Test func idsAndNamesAreUnique() {
        #expect(Set(Library.presets.map(\.id)).count == Library.presets.count)
        #expect(Set(Library.presets.map(\.name)).count == Library.presets.count)
    }

    @Test func noTwoPresetsFeelIdentical() {
        struct Feel: Hashable { let stroke: Keystroke, overrides: [KeyGroup: Keystroke], voices: [Keystroke], dynamics: String }
        let feels = Library.presets.map { Feel(stroke: $0.stroke, overrides: $0.overrides, voices: $0.voices?.strokes ?? [], dynamics: "\($0.dynamics)") }
        #expect(Set(feels).count == feels.count)
    }

    @Test(arguments: Library.presets.map(\.id))
    func staysInsideWhatTheMotorCanPlay(id: String) throws {
        let preset = try #require(Library.preset(id))
        #expect(!preset.allPulses.isEmpty)
        for pulse in preset.allPulses {
            #expect(pulse.thump == 0 || (Limits.minThump...Limits.maxThump).contains(pulse.thump))
            #expect(Limits.thumpLength.contains(pulse.thumpMS))
            #expect(pulse.thump > 0 || !pulse.tones.isEmpty)
            #expect(pulse.toneSum <= Limits.maxToneSum && pulse.lowToneSum <= Limits.maxLowToneSum)
            #expect(pulse.tones.count <= Limits.maxTones)
            for tone in pulse.tones {
                #expect(tone.hz >= Limits.minHz)
                #expect(tone.ms <= Limits.maxToneLength && tone.delay <= Limits.maxToneLength)
                if preset.family != .tunes && preset.family != .beeps { #expect(tone.hz <= 500, "audible, not tactile") }
            }
        }
    }

    @Test(arguments: Library.presets.map(\.id))
    func patternsLeaveTheMotorTimeBetweenPulses(id: String) throws {
        let preset = try #require(Library.preset(id))
        for pulses in preset.allStrokes.flatMap({ [$0.press, $0.release] }) {
            for (a, b) in zip(pulses, pulses.dropFirst()) {
                #expect(b.at >= a.at + a.length - 0.001)
                #expect(b.at >= a.at + 8, "each command takes about 4 ms to send")
            }
        }
    }

    @Test func everyPresetHasItsOwnIcon() {
        #expect(Set(Library.presets.map(\.symbol)).count == Library.presets.count)
        for p in Library.presets { #expect(NSImage(systemSymbolName: p.symbol, accessibilityDescription: nil) != nil, "\(p.id)") }
    }

    @Test func everyFamilyHasPresets() {
        for family in Preset.Family.allCases { #expect(Library.presets(in: family).count >= 5) }
        #expect(Library.presets.count == 35)
    }

    /// The motor divides 24 kHz by whole numbers, so anything else would come out as a different note.
    @Test func beepsAreOnPitch() {
        for pulse in Library.presets.filter({ $0.family == .beeps || $0.family == .tunes }).flatMap(\.allPulses) {
            for tone in pulse.tones {
                let period = 24_000 / tone.hz
                #expect(abs(period - period.rounded()) < 0.001, "\(tone.hz) Hz")
            }
        }
    }
}
