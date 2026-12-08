import Carbon.HIToolbox
import HapticCore
import SwiftUI

/// The Mac's keyboard and trackpad, drawn. Keys light up as they're typed, and clicking one plays it.
struct KeyboardView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Key: Identifiable {
        let code: Int
        var width = 1.0
        var label: String?
        var symbol: String?
        var id: Int { code }
    }

    private static let units = 14.5
    private static let rows: [[Key]] = [
        [50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24].map { Key(code: $0) } + [Key(code: 51, width: 1.5, symbol: "delete.left")],
        [Key(code: 48, width: 1.5, symbol: "arrow.right.to.line")] + [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42].map { Key(code: $0) },
        [Key(code: 57, width: 1.75, symbol: "capslock")] + [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39].map { Key(code: $0) }
            + [Key(code: 36, width: 1.75, symbol: "return")],
        [Key(code: 56, width: 2.25, symbol: "shift")] + [6, 7, 8, 9, 11, 45, 46, 43, 47, 44].map { Key(code: $0) }
            + [Key(code: 60, width: 2.25, symbol: "shift")],
        [Key(code: 63, symbol: "globe"), Key(code: 59, symbol: "control"), Key(code: 58, symbol: "option"),
         Key(code: 55, width: 1.25, symbol: "command"), Key(code: 49, width: 5, label: ""), Key(code: 54, width: 1.25, symbol: "command"),
         Key(code: 61, symbol: "option"), Key(code: 123, symbol: "arrow.left"), Key(code: 125, symbol: "arrow.down"),
         Key(code: 124, symbol: "arrow.right")],
    ]

    var body: some View {
        GeometryReader { area in
            let unit = area.size.width / Self.units
            VStack(spacing: 0) {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.element.id) { i, key in
                            let x = row[..<i].reduce(0) { $0 + $1.width } + key.width / 2
                            if key.code == 125 {
                                // Up and down share one key's space.
                                VStack(spacing: 0) {
                                    cap(Key(code: 126, symbol: "arrow.up"), unit: unit, x: x / Self.units, height: 0.46)
                                    cap(key, unit: unit, x: x / Self.units, height: 0.46)
                                }
                            } else {
                                cap(key, unit: unit, x: x / Self.units)
                            }
                        }
                    }
                }
                trackpad(unit: unit).padding(.top, unit * 0.45)
            }
        }
        .aspectRatio(Self.units / (5 * 0.92 + 0.45 + 3.6), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Keyboard. Type to feel \(model.preset.name).")
    }

    private func cap(_ key: Key, unit: CGFloat, x: Double, height: Double = 0.92) -> some View {
        let down = model.pressed.contains(key.code)
        let info = KeyInfo.from(keyCode: key.code)
        let silent = model.preset.stroke(for: info).isSilent || (info.group == .modifier && !model.settings.modifiers)
        return ZStack {
            RoundedRectangle(cornerRadius: unit * 0.16)
                .fill(down && !silent ? AnyShapeStyle(Theme.color(at: x)) : AnyShapeStyle(Color(nsColor: .controlColor)))
                .shadow(color: .black.opacity(down ? 0 : 0.18), radius: 0.5, y: 0.8)
            Group {
                if let symbol = key.symbol {
                    Image(systemName: symbol).font(.system(size: unit * (height < 0.9 ? 0.18 : 0.26)))
                } else {
                    Text(key.label ?? KeyLabels.label(key.code)).font(.system(size: unit * 0.32, design: .rounded))
                }
            }
            .foregroundStyle(down && !silent ? Color.white : Color.primary.opacity(0.75))
        }
        .opacity(silent ? 0.35 : 1)
        .padding(.horizontal, unit * 0.05)
        .padding(.vertical, unit * (height < 0.9 ? 0.025 : 0.05))
        .frame(width: unit * key.width, height: unit * height)
        .scaleEffect(down && !reduceMotion ? 0.95 : 1)
        .animation(down || reduceMotion ? nil : .easeOut(duration: 0.18), value: down)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in model.tap(key.code, true) }
            .onEnded { _ in model.tap(key.code, false) })
    }

    /// The wave of the last key, split into its way down and its way up.
    private func trackpad(unit: CGFloat) -> some View {
        let key = KeyInfo.from(keyCode: model.lastKey)
        let voice = model.preset.voices?.index(for: key, step: 0, random: 0) ?? 0
        let own = model.preset.stroke(for: key, voice: voice)
        let stroke = (own.isSilent ? model.preset.stroke(for: KeyInfo(.space)) : own).played(model.settings.direction)
        return HStack(spacing: unit * 0.3) {
            if !stroke.press.isEmpty { half(stroke.press, "arrow.down", "Key down", unit) }
            if !stroke.release.isEmpty { half(stroke.release, "arrow.up", "Key up", unit) }
        }
        .padding(unit * 0.3)
        .frame(width: unit * 7.4, height: unit * 3.6)
        .background(Color(nsColor: .controlColor), in: RoundedRectangle(cornerRadius: unit * 0.28))
        .shadow(color: .black.opacity(0.18), radius: 0.5, y: 0.8)
    }

    private func half(_ pulses: [Pulse], _ symbol: String, _ label: String, _ unit: CGFloat) -> some View {
        VStack(spacing: unit * 0.1) {
            Waveform(pulses: pulses, lineWidth: 2)
            Label(label, systemImage: symbol).font(.caption).foregroundStyle(.secondary).labelStyle(.titleAndIcon)
        }
    }
}

/// What's printed on each key in the current keyboard layout.
private enum KeyLabels {
    static func label(_ code: Int) -> String { labels[code] ?? "" }

    private static let labels: [Int: String] = {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return [:] }
            var out: [Int: String] = [:]
            for code in 0...50 {
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
                out[code] = String(utf16CodeUnits: chars, count: length).uppercased()
            }
            return out
        }
    }()
}
