import HapticCore
import SwiftUI

struct PresetsView: View {
    @Bindable var model: AppModel
    @State private var showsOptions = false

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            detail
                .toolbar {
                    ToolbarItemGroup {
                        Button { model.step(-1, hud: false) } label: { Label("Previous", systemImage: "chevron.up") }
                            .help("Previous preset (⌃⌥⌘←)")
                        Button { model.step(1, hud: false) } label: { Label("Next", systemImage: "chevron.down") }
                            .help("Next preset (⌃⌥⌘→)")
                        Button { showsOptions.toggle() } label: { Label("Options", systemImage: "gearshape") }
                            .help("Shortcuts and login")
                            .popover(isPresented: $showsOptions, arrowEdge: .bottom) { OptionsView(model: model) }
                    }
                    ToolbarItem {
                        Toggle("Haptics", isOn: $model.enabled).toggleStyle(.switch).help("Turn haptics on or off everywhere (⌃⌥⌘H)")
                    }
                }
        }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .frame(minWidth: 820, minHeight: 640)
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollViewReader { scroller in
            List(selection: Binding(get: { model.presetID }, set: { if let id = $0 { model.select(id) } })) {
                ForEach(Preset.Family.allCases, id: \.self) { family in
                    Section(family.rawValue) {
                        ForEach(Library.presets(in: family)) { row($0).tag($0.id) }
                    }
                }
            }
            .listStyle(.sidebar)
            .onChange(of: model.presetID, initial: true) { _, id in scroller.scrollTo(id) }
        }
    }

    /// Not a Label: symbols vary in width, and wide ones would touch the name.
    private func row(_ preset: Preset) -> some View {
        HStack(spacing: 8) {
            Image(systemName: preset.symbol).imageScale(.medium).foregroundStyle(.secondary).frame(width: 24, height: 18)
                .accessibilityHidden(true)
            Text(preset.name)
        }
        .help(preset.blurb)
    }

    // MARK: Preset

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Notices(model: model)
            HStack(spacing: 10) {
                Image(systemName: model.preset.symbol)
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.wave)
                    .frame(width: 52, height: 52)
                    .padding(.trailing, 4)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.preset.name).font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(model.preset.blurb).font(.title3).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.playDemo() } label: { Label("Play sample", systemImage: "play.fill") }.controlSize(.large)
            }
            .padding(.bottom, 22)

            KeyboardView(model: model)
                .opacity(model.enabled ? 1 : 0.5)
                .frame(maxWidth: 760, maxHeight: .infinity)
                .frame(maxWidth: .infinity)

            Text(model.enabled ? "Type anything, or click a key." : "Haptics are off.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 14)

            Divider().padding(.vertical, 18)
            FeelControls(model: model)
        }
        .padding(.horizontal, 30)
        .padding(.top, 8)
        .padding(.bottom, 22)
    }
}

/// Settings shared by all presets.
struct FeelControls: View {
    @Bindable var model: AppModel

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 13) {
            GridRow {
                label("Tap on")
                DirectionPicker(model: model).frame(width: 290)
            }
            GridRow {
                label("Strength")
                StrengthSlider(model: model).frame(width: 290)
            }
            GridRow {
                label("Also tap for")
                HStack(spacing: 18) {
                    Toggle("Shift, Command and other modifiers", isOn: $model.settings.modifiers)
                    Toggle("Keys held down", isOn: $model.settings.holds)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings for every preset")
    }

    private func label(_ text: String) -> some View { Text(text).gridColumnAlignment(.trailing) }
}

struct DirectionPicker: View {
    @Bindable var model: AppModel
    var body: some View {
        Picker("Tap on", selection: Binding(get: { model.settings.direction }, set: {
            model.settings.direction = $0
            model.playDemo()
        })) {
            Text("Key down").tag(Direction.down)
            Text("Both").tag(Direction.both)
            Text("Key up").tag(Direction.up)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

struct StrengthSlider: View {
    @Bindable var model: AppModel
    var body: some View {
        Slider(value: $model.settings.strength, in: 0.4...1.8) {
            Text("Strength")
        } minimumValueLabel: {
            Text("Light").foregroundStyle(.secondary)
        } maximumValueLabel: {
            Text("Strong").foregroundStyle(.secondary)
        } onEditingChanged: { editing in
            if !editing { model.playDemo() }
        }
        .labelsHidden()
    }
}

private struct OptionsView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Open at login", isOn: $model.opensAtLogin)
            Divider()
            Text("Shortcuts in any app").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                shortcut("⌃⌥⌘ ← →", "Previous or next preset")
                shortcut("⌃⌥⌘ H", "Haptics on or off")
            }
            Divider()
            // Opens the README, so how to donate can change without an app update.
            Link("Support Haptic Typing", destination: URL(string: "https://github.com/nassifdu/haptic-typing#support")!)
            Link("@dubisbuilds on X", destination: URL(string: "https://x.com/dubisbuilds")!)
        }
        .padding(18)
    }

    private func shortcut(_ keys: String, _ does: String) -> some View {
        GridRow {
            Text(keys)
            Text(does).foregroundStyle(.secondary)
        }
    }
}

/// What's stopping it from working, if anything.
private struct Notices: View {
    let model: AppModel
    var body: some View {
        if !model.trackpadWorks {
            notice("No haptic trackpad found. This needs a Force Touch trackpad: a MacBook's, or a Magic Trackpad 2 or newer.") { EmptyView() }
        }
        if !model.listening {
            notice("Only working in this window. To feel typing everywhere, turn on Haptic Typing in Input Monitoring. Nothing you type is saved.") {
                Button("Open Input Monitoring") { model.requestPermission() }
                Button("Relaunch") { model.relaunch() }.help("If it's already on and still not working")
            }
        }
    }

    private func notice<A: View>(_ text: String, @ViewBuilder actions: () -> A) -> some View {
        HStack(spacing: 10) {
            Text(text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            actions()
        }
        .padding(12)
        .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
        .padding(.bottom, 18)
    }
}
