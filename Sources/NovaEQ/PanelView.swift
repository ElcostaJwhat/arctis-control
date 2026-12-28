import NovaCore
import SwiftUI

struct PanelView: View {
    @EnvironmentObject var state: AppState
    @State private var showingSettings: Bool

    init(showingSettings: Bool = false) {
        _showingSettings = State(initialValue: showingSettings)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            // The dashboard always sets the height and Settings covers it, so the menu bar
            // window never resizes or jumps when switching.
            DashboardView()
                .opacity(showingSettings ? 0 : 1)
                .allowsHitTesting(!showingSettings)
                .accessibilityHidden(showingSettings)
                .overlay {
                    if showingSettings {
                        SettingsView().transition(.opacity.combined(with: .offset(x: 30)))
                    }
                }
                .clipped()
        }
        .frame(width: Theme.panelWidth)
        // the base answers in a few ms: read everything fresh whenever the panel opens
        // (the menu bar panel is the app's only window, so "became key" means "was opened")
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            state.refreshSettings()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if showingSettings {
                Button { show(false) } label: { CircleIcon(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Overview"))
                Text("Settings").font(.system(size: 15, weight: .semibold))
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "Arctis Control").font(.system(size: 15, weight: .semibold))
                    HStack(spacing: 5) {
                        Circle().fill(headsetOn ? Color.green : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                        Text(statusText).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Button { show(true) } label: { CircleIcon(systemName: "gearshape.fill") }
                    .buttonStyle(.plain)
                    .help(Text("Settings"))
                    .accessibilityLabel(Text("Settings"))
            }
        }
        .frame(height: 34)
        .padding(.horizontal, Theme.margin + 4)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private func show(_ settings: Bool) {
        withAnimation(.smooth(duration: 0.25)) { showingSettings = settings }
    }

    private var headsetOn: Bool { state.connected && state.settings.headsetConnected == true }

    private var statusText: String {
        guard state.connected else {
            if state.unsupportedHeadset != nil { return String(localized: "Not supported yet") }
            return String(localized: "Base station not connected")
        }
        let s = state.settings
        guard s.headsetConnected == true else {
            return s.headsetConnected == nil ? String(localized: "Connected") : String(localized: "Base connected · headset off")
        }
        switch s.headsetStatus {
        case .charging?: return String(localized: "Charging")
        case .charged?: return String(localized: "Charged")
        default: return String(localized: "Connected")
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    @EnvironmentObject var state: AppState

    private var s: NovaSettings { state.settings }
    private var headsetOn: Bool { state.connected && s.headsetConnected == true }

    var body: some View {
        VStack(spacing: Theme.spacing) {
            if state.model?.isExperimental == true { ExperimentalNote() }
            if !state.connected, let other = state.unsupportedHeadset { UnsupportedHeadsetNote(headset: other) }

            Group {
                if state.hasWireless {
                    HStack(spacing: Theme.spacing) {
                        BatteryTile(title: "Headset", icon: "headphones", percent: headsetOn ? s.headsetBattery : nil,
                                    charging: s.headsetStatus == .charging)
                        BatteryTile(title: "Spare", icon: "battery.100percent",
                                    percent: state.connected ? s.spareBattery : nil)
                    }
                    VolumeTile(audio: state.audio)
                    noiseTile
                }
                if state.chatMixEnabled { ChatMixTile(game: state.chatMixLevels.game, chat: state.chatMixLevels.chat) }
                EqualizerTile()
            }
            .disabled(!state.connected)
            .opacity(state.connected ? 1 : 0.5)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.margin)
    }

    private var noiseTile: some View {
        Tile {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    noiseButton(.off, "Off", "speaker.wave.2.fill")
                    noiseButton(.transparency, "Transparency", "ear.fill")
                    noiseButton(.anc, "ANC", "waveform.slash")
                }
                if state.connected && !headsetOn {
                    Text("Headset off: your choice is applied when you turn it on")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func noiseButton(_ mode: NovaSettings.NoiseMode, _ title: LocalizedStringKey, _ icon: String) -> some View {
        RoundModeButton(title: title, icon: icon, isOn: s.noiseMode == mode) {
            if s.noiseMode != mode { state.setNoiseMode(mode) }
        }
    }
}

/// Volume of the base; the speaker mutes and unmutes the headset in macOS
private struct VolumeTile: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var audio: HeadsetAudio
    private var s: NovaSettings { state.settings }

    var body: some View {
        Tile {
            HStack(spacing: 10) {
                Button { audio.setMuted(!audio.muted) } label: {
                    Image(systemName: audio.muted ? "speaker.slash.fill" : "speaker.fill")
                        .foregroundStyle(audio.muted ? Color.red : Color.secondary)
                        .frame(width: 18, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(audio.muted ? Text("Unmute") : Text("Mute"))
                .accessibilityLabel(audio.muted ? Text("Unmute") : Text("Mute"))
                Slider(value: Binding(get: { Double(s.volumeLevel ?? 0) }, set: { state.setVolume(Int($0.rounded())) }),
                       in: 0...Double(BaseVolume.maximum))
                    .accessibilityLabel(Text("Volume"))
                    .opacity(audio.muted ? 0.5 : 1)
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                Group {
                    if audio.muted { Text("Muted") } else { Text(verbatim: s.volumePercent.map { "\($0)%" } ?? "–") }
                }
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 38, alignment: .trailing)
            }
            .font(.system(size: 12))
        }
    }
}

/// Balance between game and chat apps, set with the dial
private struct ChatMixTile: View {
    let game: Int
    let chat: Int

    var body: some View {
        Tile {
            HStack(spacing: 10) {
                Image(systemName: "gamecontroller.fill")
                GeometryReader { geo in
                    let position = CGFloat(chat - game) / 200 + 0.5
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.12)).frame(height: 4)
                        Rectangle().fill(Color.primary.opacity(0.25)).frame(width: 1, height: 10).offset(x: geo.size.width / 2)
                        Capsule().fill(Color.accentColor).frame(width: 18, height: 8)
                            .offset(x: position * (geo.size.width - 18))
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 12)
                Image(systemName: "bubble.left.and.bubble.right.fill")
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        .help(Text(verbatim: "ChatMix"))
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "ChatMix"))
        .accessibilityValue(Text(verbatim: "\(game)% / \(chat)%"))
    }
}

// MARK: - Equalizer and profiles

private struct EqualizerTile: View {
    private enum Naming: Equatable { case new, rename(EQProfile) }

    @EnvironmentObject var state: AppState
    @State private var naming: Naming?
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        Tile {
            VStack(spacing: 10) {
                Group {
                    if naming == nil { toolbar } else { nameField }
                }
                .frame(height: 26)
                EqualizerView(bands: $state.bands).frame(height: 160)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            profileMenu
            Spacer(minLength: 6)
            actionsMenu
        }
    }

    private var profileMenu: some View {
        Menu {
            if !state.userProfiles.isEmpty {
                Section("My profiles") { ForEach(state.userProfiles) { profileItem($0) } }
            }
            Section("Presets") { ForEach(EQProfile.builtIns) { profileItem($0) } }
            Menu("Base presets") {
                ForEach(NovaSettings.basePresetNames.indices, id: \.self) { basePresetItem($0) }
                Divider()
                Menu("Game presets") {
                    ForEach(NovaSettings.gamePresetNames.keys.sorted(), id: \.self) { basePresetItem($0) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(currentName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(Text("Profiles"))
    }

    private var actionsMenu: some View {
        Menu {
            Button("Save as…") { startNaming(.new, "") }
            if let own = ownProfile {
                if state.isModified { Button("Update", action: state.overwriteSelected) }
                Button("Rename…") { startNaming(.rename(own), own.name) }
                Divider()
                Button("Delete", role: .destructive) { state.delete(own) }
            }
            Divider()
            Button("Reset", action: state.resetBands)
        } label: {
            CircleIcon(systemName: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var nameField: some View {
        HStack(spacing: 6) {
            TextField("Profile name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
                .onSubmit(commitName)
                .onExitCommand { naming = nil }
            Button { naming = nil } label: { CircleIcon(systemName: "xmark") }.help(Text("Cancel"))
            Button(action: commitName) { CircleIcon(systemName: "checkmark") }.help(Text("Save"))
        }
        .buttonStyle(.plain)
    }

    private func startNaming(_ kind: Naming, _ initial: String) {
        name = initial
        naming = kind
        DispatchQueue.main.async { nameFocused = true }
    }

    private func commitName() {
        switch naming {
        case .new?: state.saveAsNew(name: name)
        case .rename(let profile)?: state.rename(profile, to: name)
        case nil: break
        }
        naming = nil
    }

    /// The selected profile when it is one of the user's, so it can be changed
    private var ownProfile: EQProfile? {
        guard state.basePreset == nil, let sel = state.selected, !sel.builtIn else { return nil }
        return sel
    }

    private var currentName: String {
        if let preset = state.basePreset { return basePresetName(preset) }
        guard let sel = state.selected else { return String(localized: "Unsaved") }
        return state.isModified ? String(localized: "\(sel.displayName) (modified)") : sel.displayName
    }

    // a Toggle in a menu gets the native checkmark
    private func profileItem(_ profile: EQProfile) -> some View {
        Toggle(isOn: Binding(get: { state.basePreset == nil && profile.id == state.selectedID },
                             set: { _ in state.select(profile) })) { Text(verbatim: profile.displayName) }
    }

    private func basePresetItem(_ index: Int) -> some View {
        Toggle(isOn: Binding(get: { state.basePreset == index }, set: { _ in state.selectBasePreset(index) })) {
            Text(verbatim: basePresetName(index))
        }
    }

    private func basePresetName(_ index: Int) -> String {
        if NovaSettings.basePresetNames.indices.contains(index) {
            return String(localized: String.LocalizationValue(NovaSettings.basePresetNames[index]))
        }
        return NovaSettings.gamePresetNames[index] ?? "#\(index)"
    }
}

extension EQProfile {
    /// Built-in presets are translated; user profiles keep the name the user typed.
    var displayName: String {
        builtIn ? String(localized: String.LocalizationValue(name)) : name
    }
}

// MARK: - Notes

/// The wired Nova Pro is supported from Linux-Arctis-Manager's documentation, not tested here yet
private struct ExperimentalNote: View {
    var body: some View {
        Tile {
            Label("Experimental support for this model.", systemImage: "flask").font(.system(size: 11))
        }
    }
}

/// An Arctis Nova other than the Nova Pro Wireless is plugged in
private struct UnsupportedHeadsetNote: View {
    let headset: OtherHeadsetWatcher.Headset

    var body: some View {
        Tile {
            Label("Found your \(headset.name), but only the Arctis Nova Pro Wireless is supported for now.",
                  systemImage: "info.circle.fill")
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
