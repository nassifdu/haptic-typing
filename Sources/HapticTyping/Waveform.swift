import HapticCore
import SwiftUI

/// What the motor is told to do for one half of a keystroke.
struct Waveform: View {
    let pulses: [Pulse]
    var lineWidth = 1.5
    /// The shortest time the width stands for, so short taps look short.
    var minimumSpan = 30.0

    var body: some View {
        Canvas { context, size in
            let end = pulses.map { $0.at + $0.length }.max() ?? 0
            let span = max(minimumSpan, end), middle = size.height / 2
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [0, 0.5, 1].map(Theme.color)), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))

            // One line from edge to edge: flat while the motor rests.
            var path = Path()
            path.move(to: CGPoint(x: 0, y: middle))
            for pulse in pulses {
                let steps = max(24, Int(pulse.length * 20))
                for i in 0...steps {
                    let t = pulse.length * Double(i) / Double(steps)
                    path.addLine(to: CGPoint(x: (pulse.at + t) / span * size.width, y: middle - pulse.sample(t) * (middle - lineWidth)))
                }
                path.addLine(to: CGPoint(x: (pulse.at + pulse.length) / span * size.width, y: middle))
            }
            path.addLine(to: CGPoint(x: size.width, y: middle))
            context.stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
