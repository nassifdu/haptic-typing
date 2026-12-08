import HapticCore
import SwiftUI

@main
struct HapticTypingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: delegate.model) { delegate.showPresets() }
        } label: {
            Image(nsImage: delegate.model.enabled ? MenuBarIcon.on : MenuBarIcon.off)
                .accessibilityLabel("Haptic Typing")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static let presetsWindow = NSUserInterfaceItemIdentifier("presets")
    let model = AppModel()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        // Once it's set up, stay out of the way at login.
        if !model.listening || !UserDefaults.standard.bool(forKey: "launchedBefore") { showPresets() }
        UserDefaults.standard.set(true, forKey: "launchedBefore")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showPresets()
        return false
    }

    func showPresets() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 800),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Haptic Typing"
            w.contentViewController = NSHostingController(rootView: PresetsView(model: model))
            w.setContentSize(NSSize(width: 940, height: 800))
            w.identifier = Self.presetsWindow
            // A filled title bar doesn't line up with the sidebar's edge and leaves a notch in the corner.
            w.titlebarAppearsTransparent = true
            w.titlebarSeparatorStyle = .none
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            w.setFrameAutosaveName("PresetsKeyboard")
            window = w
        }
        NSApp.setActivationPolicy(.regular)   // a Dock icon while the window is open
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// A key let go in another app would otherwise stay lit.
    func windowDidResignKey(_ notification: Notification) { model.releaseAll() }

    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}

private struct MenuPanel: View {
    @Bindable var model: AppModel
    let openPresets: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $model.enabled) { Text("Haptic Typing").font(.headline).frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch)

            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Preset.Family.allCases, id: \.self) { family in
                            Text(family.rawValue).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                .padding(.top, family == Preset.Family.allCases.first ? 0 : 10)
                                .padding(.bottom, 3)
                            ForEach(Library.presets(in: family)) { row($0).id($0.id) }
                        }
                    }
                }
                .frame(height: 260)
                .onAppear { scroller.scrollTo(model.presetID, anchor: .center) }
            }
            Divider()
            DirectionPicker(model: model)
            StrengthSlider(model: model)
            if !model.listening || !model.trackpadWorks {
                Text(model.trackpadWorks ? "Needs Input Monitoring to work in other apps." : "No haptic trackpad found.")
                    .font(.callout).foregroundStyle(.orange)
            }
            Divider()
            HStack {
                Button("Open Haptic Typing", action: openPresets)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 290)
    }

    private func row(_ preset: Preset) -> some View {
        Button { model.select(preset.id) } label: {
            HStack(spacing: 6) {
                Image(systemName: preset.symbol).foregroundStyle(.secondary).frame(width: 22)
                Text(preset.name)
                Spacer()
                if preset.id == model.presetID { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
            }
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(preset.id == model.presetID ? .isSelected : [])
    }
}
