import Foundation
import HapticCore

// A small command line companion: list presets, or feel them without the app.
let args = Array(CommandLine.arguments.dropFirst())

func audition(_ preset: Preset) -> Bool {
    print("\(preset.name)  \(preset.blurb)")
    let motor = Motor()
    var ok = true
    final class Checked: HapticOutput {
        let motor: Motor; var failures = 0; var count = 0
        init(_ m: Motor) { motor = m }
        func open() -> Bool { motor.open() }
        func reset() { motor.reset() }
        func play(_ p: Pulse, strength: Double) -> Bool {
            let done = motor.play(p, strength: strength)
            count += 1
            if !done { failures += 1 }
            return done
        }
    }
    let output = Checked(motor)
    let engine = Engine(output: output, preset: preset)
    engine.playDemo()
    Thread.sleep(forTimeInterval: Engine.phrase.last!.0 + 0.35)
    engine.flush()
    if output.failures > 0 || output.count == 0 {
        print("  \(output.failures) of \(output.count) pulses failed")
        ok = false
    }
    return ok
}

switch args.first {
case "list":
    for family in Preset.Family.allCases {
        print("\n\(family.rawValue)")
        for p in Library.presets where p.family == family {
            print("  \(p.id.padding(toLength: 14, withPad: " ", startingAt: 0)) \(p.blurb)")
        }
    }
case "play" where args.count > 1:
    for id in args.dropFirst() {
        guard let p = Library.preset(id) else { print("No preset called \(id). Try: haptic list"); exit(64) }
        if !audition(p) { exit(1) }
    }
case "all":
    let failed = Library.presets.filter { !audition($0) }
    print("\n\(Library.presets.count - failed.count) of \(Library.presets.count) presets played")
    exit(failed.isEmpty ? 0 : 1)
default:
    print("usage: haptic list | haptic play <id>... | haptic all")
}
