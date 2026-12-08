import Foundation

// Small vocabulary for writing presets.

/// A thump (14 light … 62 hardest), lasting 4 ms (sharp) to 8 ms (round).
private func hit(_ thump: Double, _ ms: Double = 6, _ tones: Tone..., at: Double = 0) -> Pulse {
    Pulse(thump: thump, thumpMS: ms, tones: tones, at: at)
}
/// Tones alone, which can be softer and longer than any thump.
private func hum(_ tones: Tone..., at: Double = 0) -> Pulse {
    Pulse(thump: 0, thumpMS: 6, tones: tones, at: at)
}
private func sine(_ hz: Double, _ amp: Double, _ ms: Double, after: Double = 0) -> Tone {
    Tone(shape: .sine, hz: hz, amp: amp, ms: ms, delay: after)
}
private func square(_ hz: Double, _ amp: Double, _ ms: Double, after: Double = 0) -> Tone {
    Tone(shape: .square, hz: hz, amp: amp, ms: ms, delay: after)
}
private func saw(_ hz: Double, _ amp: Double, _ ms: Double, after: Double = 0) -> Tone {
    Tone(shape: .saw, hz: hz, amp: amp, ms: ms, delay: after)
}

/// A note that can slide from one pitch to another and fade, built from whole waves so the joins don't click.
/// `thump` puts a tap under its start: past 500 Hz a tone is heard but hardly felt.
/// One command holds about 14 ms, so longer notes become several, back to back.
private func note(_ from: Double, to: Double? = nil, _ ms: Double, _ amp: Double, fade: Double = 0.25, shape: Tone.Shape = .sine,
                  thump: Double = 0, at: Double = 0) -> [Pulse] {
    let total = ms * Limits.ticksPerMS
    var pulses: [Pulse] = []
    var tones: [Tone] = []
    var elapsed = 0.0, blockStart = 0.0

    func close() {
        guard !tones.isEmpty else { return }
        pulses.append(Pulse(thump: pulses.isEmpty ? thump : 0, thumpMS: 5, tones: tones, at: at + blockStart / Limits.ticksPerMS))
        tones = []
        blockStart = elapsed
    }
    while elapsed < total {
        let progress = elapsed / total
        let period = (Limits.ticksPerMS * 1000 / (from * pow((to ?? from) / from, progress))).rounded()
        let length = max(1, (84 / period).rounded()) * period   // about 3.5 ms
        if tones.count == 4 || elapsed - blockStart > 255 { close() }
        tones.append(Tone(shape: shape, hz: Limits.ticksPerMS * 1000 / period, amp: amp * pow(fade, progress),
                          ms: length / Limits.ticksPerMS, delay: (elapsed - blockStart) / Limits.ticksPerMS))
        elapsed += length
    }
    close()
    return pulses
}

/// Two pitches at once, in 10 ms commands. Only pitches that fit 10 ms exactly join up cleanly.
private func chord(_ a: Double, _ b: Double, blocks: Int, _ amp: Double, thump: Double = 0, fade: Double = 0.5, at: Double = 0) -> [Pulse] {
    (0..<blocks).map { i in
        let level = amp * pow(fade, Double(i))
        return Pulse(thump: i == 0 ? thump : 0, thumpMS: 5, tones: [sine(a, level, 10), sine(b, level, 10)], at: at + Double(i) * 10)
    }
}

/// The motor can only play 24,000 Hz divided by a whole number. These all are, and they form an exactly tuned major
/// pentatonic scale. It's loudest around 850 to 1,000 Hz (measured by the nospeaker project), so the ends get a push.
private let scale: [(hz: Double, amp: Double)] = [
    (400, 0.75), (500, 0.6), (600, 0.75), (24_000 / 36, 0.7), (800, 0.6), (24_000 / 27, 0.5),
    (1000, 0.5), (1200, 0.8), (24_000 / 18, 0.7), (1600, 0.65), (2000, 0.65),
]

/// Presets felt rather than heard stay at or under 500 Hz. Only the beeps and tunes go higher.
public enum Library {
    public static let presets: [Preset] = keyboards + materials + rhythm + reactive + beeps + tunes
    public static let standard = preset("linear")!

    public static func preset(_ id: String) -> Preset? { presets.first { $0.id == id } }
    public static func presets(in family: Preset.Family) -> [Preset] { presets.filter { $0.family == family } }

    private static func make(_ family: Preset.Family, _ id: String, _ name: String, _ symbol: String, _ blurb: String,
                             _ press: [Pulse], up release: [Pulse] = [], keys: [KeyGroup: Keystroke] = [:], voices: Voices? = nil,
                             _ dynamics: Dynamics = .steady, vary: Double = 0.06) -> Preset {
        Preset(id: id, name: name, symbol: symbol, family: family, blurb: blurb, stroke: Keystroke(press: press, release: release),
               overrides: keys, voices: voices, dynamics: dynamics, variation: vary)
    }

    static let keyboards: [Preset] = [
        make(.keyboards, "linear", "Linear", "arrow.down.to.line", "Smooth down, gentle up. Nothing extra.",
             [hit(26, 7)], up: [hit(16, 6)]),
        make(.keyboards, "laptop", "Scissor", "laptopcomputer", "A laptop key with a little more to say.",
             [hit(21, 5)], up: [hit(14, 4)]),
        make(.keyboards, "speed", "Speed", "hare.fill", "Sharp and immediate.",
             [hit(27, 4, sine(200, 0.06, 4))]),
        make(.keyboards, "rubber-dome", "Dome", "circle.tophalf.filled", "Squishes, collapses and lands soft.",
             [hum(sine(110, 0.14, 9)), hit(33, 8, at: 11)], up: [hit(18, 8)]),
        make(.keyboards, "buckling", "Buckling Spring", "tornado", "A heavy snap with the spring still shaking.",
             [hit(46, 5, saw(280, 0.18, 9))], up: [hit(30, 4, saw(320, 0.10, 6))]),
        make(.keyboards, "typewriter", "Typewriter", "keyboard.fill", "Typebars strike, and Return runs the carriage home.",
             [hit(36, 4, square(300, 0.12, 4))], up: [hit(16, 4)],
             keys: [
                .space: Keystroke(press: [hit(25, 8)], release: [hit(14, 4)]),
                .enter: Keystroke(press: (0..<6).map { hit(16 + Double($0), 4, at: Double($0) * 22) } + [hit(50, 8, at: 145)]),
                .delete: Keystroke(press: [hit(18, 4), hit(26, 5, at: 16)]),
                .modifier: Keystroke(press: [hit(26, 8)], release: [hit(20, 6)]),
             ]),
        make(.keyboards, "apple-light", "Trackpad", "rectangle.and.hand.point.up.left.fill", "The trackpad's own light click, on every key.",
             [hit(20, 7)], up: [hit(20, 7)], vary: 0),
    ]

    static let materials: [Preset] = [
        make(.materials, "glass", "Glass", "wineglass.fill", "A light tap that rings for a moment.",
             [hit(22, 4, sine(480, 0.12, 8))]),
        make(.materials, "chalk", "Chalk", "pencil.and.scribble", "Dry, with a little grit.",
             [hit(20, 4, saw(350, 0.14, 5))], vary: 0.15),
        make(.materials, "knock", "Knock", "door.left.hand.closed", "Knuckles on a door.",
             [hit(42, 5, sine(190, 0.22, 8))]),
        make(.materials, "timber", "Timber", "tree.fill", "Wood blocks, down and up.",
             [hit(34, 7, sine(150, 0.20, 10))], up: [hit(20, 6, sine(180, 0.08, 6))]),
        make(.materials, "zipper", "Zipper", "doc.zipper", "Teeth passing under each finger.",
             [hum(square(240, 0.20, 10.5))]),
        make(.materials, "velcro", "Velcro", "bandage.fill", "Sticks lightly, then rips on the way up.",
             [hit(16, 5)], up: [hum(saw(180, 0.28, 10.5))]),
    ]

    static let rhythm: [Preset] = [
        make(.rhythm, "see-saw", "See-Saw", "scalemass.fill", "Down and up weigh exactly the same.",
             [hit(27, 6)], up: [hit(27, 6)], vary: 0),
        make(.rhythm, "push-off", "Push Off", "arrow.up.to.line", "The kick comes when you let go.",
             [], up: [hit(32, 6)]),
        make(.rhythm, "double-tap", "Double Tap", "hand.tap.fill", "Every key knocks twice.",
             [hit(28, 5), hit(21, 5, at: 45)]),
        make(.rhythm, "echo", "Echo", "wave.3.right", "One hit and two fading copies.",
             [hit(36, 6), hit(23, 6, at: 50), hit(14, 6, at: 100)]),
        make(.rhythm, "ratchet", "Ratchet", "gearshape.fill", "Three even teeth per key.",
             [hit(18, 4), hit(18, 4, at: 17), hit(18, 4, at: 34)], vary: 0),
        make(.rhythm, "kick", "Kick Drum", "cylinder.fill", "A hit with a low push under it.",
             [hit(48, 8, sine(95, 0.34, 10.5))]),
        make(.rhythm, "drum-kit", "Drum Kit", "music.quarternote.3", "Left hand snare, right hand hat, thumbs on the kick.",
             [hit(20, 4)],
             keys: [
                .leftLetter: Keystroke(press: [hit(30, 5, saw(220, 0.22, 9))]),
                .rightLetter: Keystroke(press: [hit(15, 4, square(420, 0.10, 4))]),
                .space: Keystroke(press: [hit(48, 8, sine(95, 0.34, 10.5))]),
                .enter: Keystroke(press: [hit(50, 6, saw(260, 0.25, 10.5)), hum(saw(260, 0.16, 10.5), at: 12), hum(saw(260, 0.08, 10.5), at: 24)]),
                .delete: Keystroke(press: [hit(30, 4), hit(30, 4, at: 30)]),
             ]),
    ]

    static let reactive: [Preset] = [
        make(.reactive, "two-hands", "Two Hands", "hands.clap.fill", "Deep on the left, crisp on the right.",
             [hit(24, 6)],
             keys: [
                .leftLetter: Keystroke(press: [hit(32, 8, sine(95, 0.15, 10.5))]),
                .rightLetter: Keystroke(press: [hit(24, 4, sine(300, 0.10, 4))]),
             ]),
        make(.reactive, "momentum", "Momentum", "gauge.with.dots.needle.67percent", "Hits harder as you speed up.",
             [hit(28, 6, sine(120, 0.10, 8))], .momentum),
        make(.reactive, "calm", "Calm Down", "tortoise.fill", "Firm when you're slow, light when you're flying.",
             [hit(32, 7)], .calming),
        make(.reactive, "space-hero", "Space Bar Hero", "space", "Feathery letters, enormous space bar.",
             [hit(14, 4)],
             keys: [
                .space: Keystroke(press: [hit(52, 8, sine(95, 0.30, 10.5))]),
                .enter: Keystroke(press: [hit(60, 8), hit(30, 8, at: 60)]),
             ]),
        make(.reactive, "punctuation", "Big Keys Only", "return", "Letters stay still. Space, Return and Delete answer.",
             [],
             keys: [
                .space: Keystroke(press: [hit(26, 7)]),
                .enter: Keystroke(press: [hit(40, 8)], release: [hit(20, 6)]),
                .delete: Keystroke(press: [hit(22, 4)]),
                .modifier: Keystroke(press: [hit(17, 5)]),
             ]),
    ]

    static let beeps: [Preset] = [
        make(.beeps, "boop", "Boop", "nose.fill", "A soft, round nudge on the nose.",
             note(24_000 / 36, to: 480, 28, 0.6, thump: 18), up: note(480, to: 600, 14, 0.35)),
        make(.beeps, "bonk", "Bonk", "hammer.fill", "A real thud, with a cartoon drop in pitch.",
             note(900, to: 320, 34, 0.6, fade: 0.35, thump: 40), up: note(400, 10, 0.35, thump: 16)),
        make(.beeps, "bee-boop", "Bee-Boop", "arrow.up.arrow.down", "Beep on the way down, boop on the way up.",
             note(1200, 26, 0.75, fade: 0.6, thump: 16), up: note(800, 26, 0.55, fade: 0.5, thump: 14), vary: 0),
        make(.beeps, "blip", "Blip", "gamecontroller.fill", "Text scrolling in an old video game.",
             note(960, 14, 0.4, fade: 0.8, shape: .square, thump: 14), up: [], vary: 0),
        make(.beeps, "sonar", "Sonar", "dot.radiowaves.up.forward", "A ping that takes its time to fade.",
             note(1000, 110, 0.6, fade: 0.05, thump: 24)),
    ]

    static let tunes: [Preset] = [
        make(.tunes, "xylophone", "Xylophone", "pianokeys", "Low notes on the left, high on the right.",
             [hit(20, 5)],
             keys: [.space: Keystroke(press: note(400, 45, 0.75, thump: 30)),
                    .enter: Keystroke(press: chord(800, 1200, blocks: 5, 0.4, thump: 34, fade: 0.65))],
             voices: Voices(strokes: scale.map { n in
                 Keystroke(press: note(n.hz, 40, n.amp, fade: 0.12, thump: 20), release: note(n.hz, 8, n.amp * 0.35))
             }, pick: .column)),
        make(.tunes, "staircase", "Staircase", "stairs", "Every letter steps up the scale. Space starts over.",
             [hit(18, 5)],
             keys: [.space: Keystroke(press: note(400, 36, 0.75, thump: 28)),
                    .enter: Keystroke(press: note(800, 24, 0.6, thump: 28) + note(1200, 24, 0.75, at: 60) + note(1600, 50, 0.65, at: 120)),
                    .delete: Keystroke(press: note(800, to: 400, 34, 0.6, thump: 18))],
             voices: Voices(strokes: scale.dropFirst(1).map { n in
                 Keystroke(press: note(n.hz, 30, n.amp, fade: 0.25, thump: 16), release: note(n.hz, 8, n.amp * 0.3))
             }, pick: .climb)),
        make(.tunes, "robot", "Robot", "poweroutlet.type.b.fill", "A small droid with opinions about every key.",
             [hit(18, 5)],
             keys: [.space: Keystroke(press: note(1600, to: 500, 46, 0.65, fade: 0.6, thump: 20)),
                    .enter: Keystroke(press: note(600, to: 2000, 40, 0.65, fade: 0.9, thump: 24) + note(2000, to: 1000, 40, 0.6, at: 50))],
             voices: Voices(strokes: [(600.0, 1000.0), (1000, 600), (1333, 1333), (800, 1600), (1600, 1200), (2000, 1333), (500, 500), (1000, 2000)].map {
                 Keystroke(press: note($0.0, to: $0.1, 26, 0.6, fade: 0.7, thump: 14), release: note($0.1, 8, 0.3))
             }, pick: .random)),
        make(.tunes, "touch-tone", "Touch-Tone", "circle.grid.3x3.fill", "Two notes per key, like dialing a phone.",
             [hit(18, 5)],
             keys: [.space: Keystroke(press: chord(500, 600, blocks: 4, 0.4, thump: 18, fade: 0.85))],
             voices: Voices(strokes: [500.0, 600, 800, 1000].flatMap { low in
                 [1200.0, 1500, 1600, 2000].map { high in
                     Keystroke(press: chord(low, high, blocks: 4, 0.4, thump: 14, fade: 0.85), release: [hit(14, 4)])
                 }
             }, pick: .grid), vary: 0),
        make(.tunes, "arcade", "Arcade", "arcade.stick", "Blips for letters, a coin on Return.",
             note(800, 12, 0.4, fade: 0.7, shape: .square, thump: 18), up: note(1000, 7, 0.2, shape: .square),
             keys: [.space: Keystroke(press: note(300, to: 800, 45, 0.4, fade: 0.7, shape: .square, thump: 24)),
                    .enter: Keystroke(press: note(1000, 45, 0.4, fade: 0.9, shape: .square, thump: 26)
                                      + note(24_000 / 18, 130, 0.5, fade: 0.1, shape: .square, at: 60)),
                    .delete: Keystroke(press: note(800, to: 250, 50, 0.4, fade: 0.5, shape: .square, thump: 20))]),
    ]
}
