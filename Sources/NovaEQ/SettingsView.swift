import NovaCore
import SwiftUI

/// Settings page, laid out like System Settings
struct SettingsView: View {
    @EnvironmentObject var state: AppState
    private var s: NovaSettings { state.settings }

    var body: some View {
        Form {
            Group {
                soundSection
                microphoneSection
            }
            .disabled(!state.connected)
            ChatMixSettings()
            if state.hasWireless { headsetSection.disabled(!state.connected) }
            displaySection.disabled(!state.connected)
            if state.hasWireless { TroubleshootingSection(audio: state.audio) }
            generalSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        .controlSize(.small)
        // `--scroll-end` opens the page scrolled to the bottom (design snapshots)
        .defaultScrollAnchor(CommandLine.arguments.contains("--scroll-end") ? .bottom : .top)
    }

    private var soundSection: some View {
        Section("Sound") {
            if state.hasWireless {
                toggle("Keyboard volume keys", "The Mac volume keys change the base volume while the headset is the sound output.",
                       isOn: state.volumeKeysEnabled, set: state.setVolumeKeysEnabled)
                if state.volumeKeysEnabled {
                    VolumeKeysPermission(keys: state.volumeKeys)
                    Picker(selection: Binding(get: { state.volumeStep }, set: { state.setVolumeStep($0) })) {
                        ForEach(BaseVolume.steps, id: \.self) { n in
                            Text(verbatim: "\(n)  (\(BaseVolume.percent(n))%)").tag(n)
                        }
                    } label: {
                        Text("Volume step")
                        Text("How much each key press changes the volume, out of the 56 levels of the base")
                    }
                }
            }
            toggle("High gain", "More maximum volume; may add hiss and distortion", isOn: s.highGain) { on in
                state.set(.highGain, on ? 2 : 1) { $0.highGain = on }
            }
            if state.hasWireless {
                level("Transparency level", value: s.transparencyLevel) { v in
                    state.set(.transparencyLevel, v) { $0.transparencyLevel = v }
                }
            }
            LabeledContent("Surround") { Text(s.surround == true ? "On" : "Off") }
        }
    }

    private var microphoneSection: some View {
        Section("Microphone") {
            Picker(selection: choice(s.sidetone) { v in state.set(.sidetone, v) { $0.sidetone = v } }) {
                Text("Off").tag(Int?.some(0))
                Text("Low").tag(Int?.some(1))
                Text("Medium").tag(Int?.some(2))
                Text("High").tag(Int?.some(3))
            } label: {
                Text("Sidetone")
                Text("How much of your own voice you hear in the headset")
            }
            toggle("Max in Discord calls", "Sets the sidetone to High when a Discord call starts and turns it off when the call ends",
                   isOn: state.callSidetoneEnabled, set: state.setCallSidetoneEnabled)
            level("Mic volume", value: s.micVolume) { v in state.set(.micVolume, v) { $0.micVolume = v } }
            if state.hasWireless {
                level("Mic mute LED", value: s.micLEDBrightness) { v in
                    state.set(.micLEDBrightness, v) { $0.micLEDBrightness = v }
                }
            }
        }
    }

    /// Battery, radio and Bluetooth: only the wireless base has them
    private var headsetSection: some View {
        Section("Headset") {
            toggle("Notify at \(BatteryAlert.threshold)% battery", "Swapping the battery before it is empty makes it last longer",
                   isOn: state.batteryAlertEnabled, set: state.setBatteryAlertEnabled)
            VStack(alignment: .leading, spacing: 6) {
                Text("Battery, last 12 hours")
                HistoryChart(values: state.batteryHistory.map { Double($0.percent) }).frame(height: 40)
            }
            Picker(selection: choice(s.rangeMode) { range in
                state.set(.wirelessMode, range ? 1 : 0) { $0.rangeMode = range }
            }) {
                Text("Speed").tag(Bool?.some(false))
                Text("Range").tag(Bool?.some(true))
            } label: {
                Text("Wireless mode")
                Text("Speed: lowest latency (gaming). Range: more stable connection over a longer distance, ideal for music")
            }
            timer("Auto power off", value: s.autoOffMinutes) { m in
                state.set(.autoOff, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.autoOffMinutes = m }
            }
            LabeledContent("Bluetooth") { Text(bluetoothLabel) }
            toggle("Bluetooth at power on", "Turns on the headset Bluetooth when you power it on", isOn: s.bluetoothOnStartup) { on in
                state.set(.bluetoothOnStartup, on ? 1 : 0) { $0.bluetoothOnStartup = on }
            }
            Picker(selection: choice(s.bluetoothCall) { v in state.set(.bluetoothCall, v) { $0.bluetoothCall = v } }) {
                Text("Off").tag(Int?.some(0))
                Text("On").tag(Int?.some(1))
                Text("Auto").tag(Int?.some(2))
            } label: {
                Text("Bluetooth calls")
                Text("How the headset handles audio during Bluetooth calls")
            }
        }
    }

    private var displaySection: some View {
        Section("Base station display") {
            level("Brightness", value: s.oledBrightness) { v in state.set(.oledBrightness, v) { $0.oledBrightness = v } }
            timer("Dim after", value: s.dimTimerMinutes) { m in
                state.set(.dimTimer, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.dimTimerMinutes = m }
            }
            if state.hasWireless {
                Picker("Home screen", selection: choice(s.simpleHomeScreen) { simple in
                    state.set(.homeScreen, simple ? 1 : 0) { $0.simpleHomeScreen = simple }
                }) {
                    Text("Detailed").tag(Bool?.some(false))
                    Text("Simple").tag(Bool?.some(true))
                }
            }
        }
    }

    private var generalSection: some View {
        Section("General") {
            toggle("Open at login", isOn: state.launchAtLogin, set: state.setLaunchAtLogin)
            LanguagePicker()
            LabeledContent("Version") { Text(verbatim: appVersion) }
            LabeledContent("Based on") {
                Link(destination: URL(string: "https://github.com/alessandroros/NovaEQ")!) {
                    Text(verbatim: "NovaEQ 1.3.1")
                }
            }
            Button("Quit Arctis Control") { NSApp.terminate(nil) }
                .frame(maxWidth: .infinity)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    private var bluetoothLabel: String {
        switch s.bluetooth {
        case .off?: return String(localized: "Off")
        case .pairing?: return String(localized: "Pairing")
        case .connected?: return String(localized: "Connected")
        case .notConnected?: return String(localized: "Not connected")
        case .busy?: return String(localized: "In use")
        case .error?: return String(localized: "Error")
        case nil: return "–"
        }
    }

    // MARK: - Rows

    /// Only real changes reach the headset
    private func choice<T: Equatable>(_ value: T?, set: @escaping (T) -> Void) -> Binding<T?> {
        Binding(get: { value }, set: { if let new = $0, new != value { set(new) } })
    }

    private func toggle(_ title: LocalizedStringKey, _ detail: LocalizedStringKey? = nil, isOn: Bool?,
                        set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn ?? false }, set: { if $0 != isOn { set($0) } })) {
            Text(title)
            if let detail { Text(detail) }
        }
        .toggleStyle(.switch)
    }

    private func level(_ title: LocalizedStringKey, value: Int?, set: @escaping (Int) -> Void) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Slider(value: Binding(get: { Double(value ?? 1) },
                                      set: { let v = Int($0.rounded()); if v != value { set(v) } }), in: 1...10)
                    .labelsHidden()
                    .frame(width: 100)
                Text(verbatim: value.map(String.init) ?? "–").monospacedDigit().frame(width: 18, alignment: .trailing)
            }
        }
    }

    private func timer(_ title: LocalizedStringKey, value: Int?, set: @escaping (Int) -> Void) -> some View {
        Picker(title, selection: choice(value, set: set)) {
            ForEach(NovaSettings.timerMinutes, id: \.self) { m in
                (m == 0 ? Text("Never") : Text("\(m) min")).tag(Int?.some(m))
            }
        }
    }
}

/// Two things to try when the headset crackles, from the lightest
private struct TroubleshootingSection: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var audio: HeadsetAudio

    var body: some View {
        Section("Troubleshooting") {
            Toggle(isOn: Binding(get: { state.autoRepairEnabled }, set: { state.setAutoRepairEnabled($0) })) {
                Text("Automatic crackling repair")
                Text("After many volume or equalizer changes, the sound is cut for half a second to realign the base. Never during a call")
            }
            .toggleStyle(.switch)
            row("Restart the sound", "If the headset crackles, try this first. The sound stops for about 2 seconds",
                busy: audio.restarting) { Task { await audio.restartStream() } }
            row("Restart the wireless link", "If it still crackles. The headset may disconnect for a few seconds",
                busy: state.relinking, action: state.restartWirelessLink)
        }
        .disabled(!state.connected || audio.restarting || state.relinking)
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, busy: Bool,
                     action: @escaping () -> Void) -> some View {
        LabeledContent {
            if busy { ProgressView().controlSize(.small) } else { Button("Restart", action: action) }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}

/// Shown until macOS allows the app to receive the volume keys
private struct VolumeKeysPermission: View {
    @ObservedObject var keys: VolumeKeyTap

    var body: some View {
        if !keys.authorized {
            Button(action: keys.requestPermission) {
                Label("Allow in Accessibility…", systemImage: "exclamationmark.triangle.fill")
            }
        }
    }
}
