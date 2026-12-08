import SwiftUI

/// A brief label near the bottom of the screen when a shortcut changes something. Never takes focus.
@MainActor
enum HUD {
    private static var panel: NSPanel?
    private static var hide: DispatchWorkItem?

    static func show(_ title: String, _ detail: String, symbol: String) {
        let view = NSHostingView(rootView: Label(title: title, detail: detail, symbol: symbol))
        let size = view.fittingSize
        let panel = panel ?? make()
        self.panel = panel
        panel.contentView = view
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.minY + 90, width: size.width, height: size.height), display: true)
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide?.cancel()
        let work = DispatchWorkItem { panel.orderOut(nil) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private static func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return p
    }

    private struct Label: View {
        let title: String, detail: String, symbol: String
        var body: some View {
            VStack(spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: symbol).font(.title3).foregroundStyle(Theme.wave)
                    Text(title).font(.title3.weight(.semibold))
                }
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            .fixedSize()
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
