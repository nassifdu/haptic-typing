// Draws the app icon: a pulse that swells toward the middle, on a white tile. Usage: icon <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = CGFloat(px) / 1024
    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u), xRadius: 185 * u, yRadius: 185 * u)
    NSColor.white.setFill(); tile.fill()
    // Overlapping dots instead of a stroke, so the line can swell from thin ends to a heavy middle.
    let wave = NSBezierPath()
    for i in 0...4000 {
        let x = Double(i) / 4000, d = (x - 0.5) / 0.17, bell = exp(-d * d / 2)
        let r = (12 + 15 * bell) * u
        let p = NSPoint(x: (205 + 614 * x) * u, y: (525 + 245 * bell * cos((x - 0.5) * 25)) * u)
        wave.appendOval(in: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
    wave.addClip()
    NSGradient(colors: [NSColor(red: 1.00, green: 0.70, blue: 0.16, alpha: 1), NSColor(red: 0.98, green: 0.33, blue: 0.20, alpha: 1),
                        NSColor(red: 0.86, green: 0.16, blue: 0.52, alpha: 1)])!
        .draw(from: NSPoint(x: 205 * u, y: 700 * u), to: NSPoint(x: 819 * u, y: 340 * u),
              options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
