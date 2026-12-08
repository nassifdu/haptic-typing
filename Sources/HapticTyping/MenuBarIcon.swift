import AppKit

/// The app icon's wave in one colour. As a template image, macOS tints it to suit the menu bar.
enum MenuBarIcon {
    static let on = draw(opacity: 1)
    static let off = draw(opacity: 0.4)

    private static func draw(opacity: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            // Overlapping dots, so the line can swell toward the middle.
            let wave = NSBezierPath()
            for i in 0...600 {
                let x = Double(i) / 600, d = (x - 0.5) / 0.18, bell = exp(-d * d / 2)
                let r = 0.55 + 0.5 * bell
                let p = NSPoint(x: 1 + 18 * x, y: 8.3 + 6.4 * bell * cos((x - 0.5) * 23))
                wave.appendOval(in: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            }
            NSColor.black.withAlphaComponent(opacity).setFill()
            wave.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
