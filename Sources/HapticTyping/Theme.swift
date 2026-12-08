import SwiftUI

/// The app icon's colours, left to right. Used only for what the motor is doing: lit keys and waves.
enum Theme {
    private static let stops: [(r: Double, g: Double, b: Double)] = [(1, 0.70, 0.16), (0.98, 0.33, 0.20), (0.86, 0.16, 0.52)]

    static let wave = LinearGradient(colors: [0, 0.5, 1].map(color), startPoint: .leading, endPoint: .trailing)

    /// The gradient's colour at `x`, 0 at the left edge and 1 at the right.
    static func color(at x: Double) -> Color {
        let p = max(0, min(1, x)) * 2, i = min(1, Int(p)), t = p - Double(i)
        let a = stops[i], b = stops[i + 1]
        return Color(red: a.r + (b.r - a.r) * t, green: a.g + (b.g - a.g) * t, blue: a.b + (b.b - a.b) * t)
    }
}
