import Foundation
import Testing
@testable import HapticCore

private let a = KeyInfo(.leftLetter)

private func strength(_ planner: inout Planner, _ id: String, _ key: KeyInfo, at time: Double, _ phase: KeyEvent.Phase = .press,
                      _ settings: FeelSettings = FeelSettings()) -> Double? {
    planner.plan(KeyEvent(key, phase, time: time), preset: Library.preset(id)!, settings: settings, random: 0).first?.strength
}

@Suite struct PlannerTests {
    /// Every control has to do something on every preset.
    @Test(arguments: Library.presets.map(\.id))
    func everyPresetAnswersToEverySetting(id: String) {
        let preset = Library.preset(id)!
        func taps(_ direction: Direction, _ key: KeyInfo, modifiers: Bool = true, holds: Bool = false) -> [Int] {
            var p = Planner(), s = FeelSettings()
            s.direction = direction; s.modifiers = modifiers; s.holds = holds
            return [KeyEvent.Phase.press, .hold, .release].map { p.plan(KeyEvent(key, $0, time: 0), preset: preset, settings: s, random: 0).count }
        }
        // Big Keys Only leaves letters alone on purpose.
        for key in id == "punctuation" ? [KeyInfo(.space), KeyInfo(.enter)] : [a, KeyInfo(.space), KeyInfo(.enter), KeyInfo(.other)] {
            let down = taps(.down, key), both = taps(.both, key), up = taps(.up, key)
            #expect(down[0] > 0 && down[2] == 0)
            #expect(both[0] > 0 && both[2] > 0)
            #expect(up[0] == 0 && up[2] > 0)
            #expect(down[1] == 0)
            for direction in Direction.allCases { #expect(taps(direction, key, holds: true)[1] > 0) }
        }
        #expect(taps(.both, KeyInfo(.modifier))[0] > 0)
        #expect(taps(.both, KeyInfo(.modifier), modifiers: false) == [0, 0, 0])
    }

    @Test func pitchFollowsTheKeyOrTheWord() {
        func hz(_ p: inout Planner, _ id: String, _ code: Int, _ t: Double) -> Double {
            let key = KeyInfo.from(keyCode: code)
            defer { _ = p.plan(KeyEvent(key, .release, time: t), preset: Library.preset(id)!, settings: FeelSettings(), random: 0) }
            return p.plan(KeyEvent(key, .press, time: t), preset: Library.preset(id)!, settings: FeelSettings(), random: 0)[0].pulse.tones[0].hz
        }
        var p = Planner()
        #expect(hz(&p, "xylophone", 12, 0) < hz(&p, "xylophone", 35, 0.1))   // Q is lower than P
        p = Planner()
        let first = hz(&p, "staircase", 0, 0), second = hz(&p, "staircase", 0, 0.1)
        _ = hz(&p, "staircase", 49, 0.2)
        // Shift before a capital must not use up the first step.
        _ = p.plan(KeyEvent(KeyInfo(.modifier), .press, time: 0.25), preset: Library.preset("staircase")!, settings: FeelSettings(), random: 0)
        #expect(second > first)
        #expect(hz(&p, "staircase", 0, 0.3) == first)
    }

    @Test func strengthNeverPassesTheLimit() {
        var s = FeelSettings(); s.strength = 5
        for preset in Library.presets {
            for group in KeyGroup.allCases {
                var p = Planner()
                for phase in [KeyEvent.Phase.press, .release] {
                    for step in p.plan(KeyEvent(KeyInfo(group, row: 4), phase, time: 0), preset: preset, settings: s, random: 1) {
                        #expect(step.pulse.thump * step.strength <= Limits.maxThump + 0.001)
                        #expect(step.pulse.toneSum * step.strength <= Limits.maxToneSum + 0.001)
                        #expect(step.pulse.lowToneSum * step.strength <= Limits.maxLowToneSum + 0.001)
                    }
                }
            }
        }
    }

    @Test func speedPresetsFollowSpeed() {
        func settled(_ id: String, gap: Double) -> Double {
            var p = Planner(), last = 0.0
            for i in 0..<30 { last = strength(&p, id, a, at: Double(i) * gap)! }
            return last
        }
        #expect(settled("momentum", gap: 0.09) > settled("momentum", gap: 0.4))
        #expect(settled("calm", gap: 0.09) < settled("calm", gap: 0.4))
    }

    @Test func keysMapToTheirPlace() {
        #expect(KeyInfo.from(keyCode: 0).group == .leftLetter)     // A
        #expect(KeyInfo.from(keyCode: 38).group == .rightLetter)   // J
        #expect(KeyInfo.from(keyCode: 49) == KeyInfo(.space, row: 4))
        #expect(KeyInfo.from(keyCode: 36).group == .enter)
        #expect(KeyInfo.from(keyCode: 51).group == .delete)
        #expect(KeyInfo.from(keyCode: 999).group == .other)
    }
}

private final class Recorder: HapticOutput {
    var played: [(pulse: Pulse, time: Double)] = []
    var works = true
    func open() -> Bool { works }
    func reset() {}
    func play(_ pulse: Pulse, strength: Double) -> Bool {
        played.append((pulse, ProcessInfo.processInfo.systemUptime))
        return works
    }
}

@Suite(.serialized) struct EngineTests {
    @Test func patternsPlayInOrderAndOnTime() {
        let out = Recorder(), preset = Library.preset("echo")!
        let engine = Engine(output: out, preset: preset)
        engine.handle(KeyEvent(a, .press))
        Thread.sleep(forTimeInterval: 0.2)
        engine.flush()
        #expect(out.played.map(\.pulse) == preset.stroke.press)
        let late = (out.played[2].time - out.played[0].time) * 1000 - 100
        #expect(abs(late) < 5)
    }

    @Test func aNewPressCutsOffTheOldPattern() {
        let out = Recorder(), engine = Engine(output: out, preset: Library.preset("echo")!)
        engine.handle(KeyEvent(a, .press))
        Thread.sleep(forTimeInterval: 0.02)
        engine.handle(KeyEvent(a, .press))
        Thread.sleep(forTimeInterval: 0.2)
        engine.flush()
        #expect(out.played.count == 4)
    }

    @Test func staleKeysAreDropped() {
        let out = Recorder(), engine = Engine(output: out, preset: Library.preset("linear")!)
        engine.handle(KeyEvent(a, .press, time: ProcessInfo.processInfo.systemUptime - 1))
        engine.flush()
        #expect(out.played.isEmpty)
    }

    @Test func typingStopsTheDemo() {
        let out = Recorder(), engine = Engine(output: out, preset: Library.preset("speed")!)
        engine.playDemo(after: 0.05)
        engine.handle(KeyEvent(a, .press))
        Thread.sleep(forTimeInterval: 0.4)
        engine.flush()
        #expect(out.played.count == 1)
    }
}
