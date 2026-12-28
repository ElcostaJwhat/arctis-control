import AppKit
import Foundation
import NovaCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    struct BatteryPoint { let date: Date; let percent: Int }

    /// `--demo` fills the UI with sample data and never touches the device (screenshots, design work)
    static let shared = AppState(demo: CommandLine.arguments.contains("--demo"))

    @Published private(set) var userProfiles: [EQProfile] = []
    @Published private(set) var selectedID: UUID?
    @Published var bands: [Double] = Array(repeating: 0, count: NovaDevice.bandCount) {
        didSet { if bands != oldValue { scheduleApply() } }
    }
    @Published private(set) var connected = false
    /// The connected base, nil while none is
    @Published private(set) var model: NovaDevice.Model?
    /// Wireless-only controls (battery, ANC, Bluetooth…) apply; true while nothing is connected
    var hasWireless: Bool { model?.isWireless ?? true }
    @Published private(set) var settings = NovaSettings()
    /// Noise mode picked while the headset was off: the headset ignores the base's value
    /// when it powers on, so it is sent again as soon as the headset connects
    @Published private(set) var pendingNoiseMode: NovaSettings.NoiseMode?
    private var pendingNoiseTask: Task<Void, Never>?
    /// A plugged-in Arctis Nova that NovaEQ does not support yet (Nova 7, Nova Pro wired…)
    @Published private(set) var unsupportedHeadset: OtherHeadsetWatcher.Headset?
    private let otherHeadsets = OtherHeadsetWatcher()
    /// A preset stored in the base (0-3, or a game preset chosen on the knob) instead of our custom EQ
    @Published private(set) var basePreset: Int? = UserDefaults.standard.object(forKey: "basePreset") as? Int {
        didSet { if !demo { UserDefaults.standard.set(basePreset, forKey: "basePreset") } }
    }
    /// Headset battery over the last 12 hours (in memory only)
    @Published private(set) var batteryHistory: [BatteryPoint] = []
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    // ChatMix (software, see ChatMixEngine)
    @Published private(set) var chatMixEnabled = UserDefaults.standard.bool(forKey: "chatMixEnabled")
    /// Dial levels 0…100 reported by the base while the dial is in ChatMix mode
    @Published private(set) var chatMixLevels = (game: 100, chat: 100)
    /// Bundle IDs of the apps treated as chat
    @Published private(set) var chatApps: [String] =
        UserDefaults.standard.stringArray(forKey: "chatApps") ?? AppState.defaultChatApps
    /// Why ChatMix could not start (e.g. audio permission denied), shown in Settings
    @Published private(set) var chatMixError: String?
    static let chatMixSupported: Bool = { if #available(macOS 14.2, *) { return true } else { return false } }()

    static let defaultChatApps = [
        "com.hnc.Discord", "us.zoom.xos", "com.microsoft.teams2", "com.tinyspeck.slackmacgap",
        "com.apple.FaceTime", "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram", "com.skype.skype",
    ]
    private var chatMixEngine: AnyObject?

    // Low battery notification and automatic sidetone in Discord calls (both on by default)
    @Published private(set) var batteryAlertEnabled = UserDefaults.standard.object(forKey: "batteryAlert") as? Bool ?? true
    @Published private(set) var callSidetoneEnabled = UserDefaults.standard.object(forKey: "callSidetone") as? Bool ?? true
    private var batteryAlert = BatteryAlert()
    private let callMonitor = CallMonitor()

    // Keyboard volume keys
    @Published private(set) var volumeKeysEnabled = UserDefaults.standard.object(forKey: "volumeKeys") as? Bool ?? true
    /// Notches of the base per key press
    @Published private(set) var volumeStep: Int = {
        let saved = UserDefaults.standard.object(forKey: "volumeStep") as? Int ?? BaseVolume.defaultStep
        return min(max(saved, BaseVolume.steps.lowerBound), BaseVolume.steps.upperBound)
    }()
    let volumeKeys = VolumeKeyTap()
    private var pendingVolume: (steps: Int, since: Date)?
    /// When the volume was last read or written: the knob can change it without telling us
    private var volumeKnownAt = Date.distantPast

    private let device = NovaDevice()
    private let store = ProfileStore()
    private var applyTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var throttle = CommandThrottle()
    private var equalizerSentAt = Date.distantPast
    let audio = HeadsetAudio()
    /// Reopens the audio stream by itself after many volume or equalizer changes
    @Published private(set) var autoRepairEnabled = UserDefaults.standard.object(forKey: "autoRepair") as? Bool ?? true
    private var resync = ResyncPolicy()
    private var resyncTask: Task<Void, Never>?
    private var volumeSentAt = Date.distantPast
    private var knobTask: Task<Void, Never>?
    /// The wireless link is being restarted (troubleshooting)
    @Published private(set) var relinking = false
    private var pollTimer: Timer?
    private let demo: Bool

    var allProfiles: [EQProfile] { EQProfile.builtIns + userProfiles }
    var selected: EQProfile? { allProfiles.first { $0.id == selectedID } }
    /// The sliders no longer match the selected profile
    var isModified: Bool { selected.map { $0.bands != bands } ?? true }

    init(demo: Bool = false) {
        self.demo = demo
        if demo {
            loadDemo()
            if CommandLine.arguments.contains("--demo-wired") { model = .proWired } // screenshots of the wired base
            if CommandLine.arguments.contains("--demo-unsupported") {
                // screenshots of the "not supported yet" state
                connected = false
                settings = NovaSettings()
                unsupportedHeadset = .init(name: "Arctis Nova 7", productID: 0x2202)
            }
            return
        }
        let snap = store.load()
        userProfiles = snap.profiles
        selectedID = snap.selectedID
        bands = snap.currentBands

        device.onConnectionChange = { [weak self] connected in
            Task { @MainActor in self?.handleConnection(connected) }
        }
        device.onReport = { [weak self] report in
            Task { @MainActor in self?.handle(report) }
        }
        device.start()

        otherHeadsets.onChange = { [weak self] list in
            Task { @MainActor in self?.unsupportedHeadset = list.first }
        }
        otherHeadsets.start()

        // give the dial back its normal volume role and restore app audio when NovaEQ quits
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.shutDownChatMix()
                self?.saveNow()
                self?.endCallSidetone()
            }
        }

        callMonitor.onChange = { [weak self] inCall in
            guard let self else { return }
            if inCall { self.startCallSidetone() } else { self.turnOffSidetone(); self.scheduleResync() }
        }
        if callSidetoneEnabled { callMonitor.start() }
        audio.start()
        if batteryAlertEnabled { Notifier.shared.requestPermission() }

        volumeKeys.shouldHandle = { [weak self] in self?.connected == true && self?.model?.isWireless == true }
        volumeKeys.onKey = { [weak self] up in
            guard let self else { return }
            if up, self.audio.muted { self.audio.setMuted(false) } // like macOS does
            self.changeVolume(by: up ? self.volumeStep : -self.volumeStep)
        }
        if volumeKeysEnabled {
            // ask for the permission by itself only once; the button in Settings asks again
            let asked = UserDefaults.standard.bool(forKey: "volumeKeysAsked")
            UserDefaults.standard.set(true, forKey: "volumeKeysAsked")
            volumeKeys.start(prompt: !asked)
        }

        // battery, ANC and headset state are not always notified: read them again every 30 s
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.device.send(.readWireless)
                self?.device.send(.readAudio) // volume follows the base knob
            }
        }
    }

    // MARK: - EQ profiles

    func select(_ profile: EQProfile) {
        basePreset = nil
        selectedID = profile.id
        applyTask?.cancel()
        bands = profile.bands
        applyNow()
        scheduleSave()
    }

    func saveAsNew(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let profile = EQProfile(name: trimmed.isEmpty ? String(localized: "Profile \(userProfiles.count + 1)") : trimmed, bands: bands)
        userProfiles.append(profile)
        selectedID = profile.id
        device.saveState()
        persist()
    }

    func overwriteSelected() {
        guard let id = selectedID, let i = userProfiles.firstIndex(where: { $0.id == id }) else { return }
        userProfiles[i].bands = bands
        device.saveState()
        persist()
    }

    func rename(_ profile: EQProfile, to name: String) {
        guard let i = userProfiles.firstIndex(where: { $0.id == profile.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        userProfiles[i].name = trimmed
        persist()
    }

    func delete(_ profile: EQProfile) {
        userProfiles.removeAll { $0.id == profile.id }
        if selectedID == profile.id { selectedID = nil }
        persist()
    }

    func resetBands() { bands = Array(repeating: 0, count: NovaDevice.bandCount) }

    // MARK: - Base station settings

    /// Writes a setting; the flash save is batched shortly after,
    /// so dragging a slider does not write to memory at every step.
    func set(_ command: NovaDevice.Command, _ value: Int, persist: Bool = true,
             _ local: (inout NovaSettings) -> Void) {
        local(&settings)
        send(command, UInt8(clamping: value))
        if persist { scheduleSave() }
    }

    /// Sends at most one value every 60 ms per setting: a flood of commands can upset the base
    private func send(_ command: NovaDevice.Command, _ value: UInt8) {
        if command == .volume {
            volumeSentAt = Date()
            noteStreamDisturbance()
        }
        switch throttle.submit(command.rawValue, value, at: ProcessInfo.processInfo.systemUptime) {
        case .send: device.set(command, value, persist: false)
        case .wait: break
        case .scheduleFlush:
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(CommandThrottle.interval))
                guard let self,
                      let latest = self.throttle.flush(command.rawValue, at: ProcessInfo.processInfo.systemUptime) else { return }
                self.device.set(command, latest, persist: false)
            }
        }
    }

    /// One flash write once the changes stop
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Does nothing when no save is waiting
    private func saveNow() {
        guard let task = saveTask else { return }
        task.cancel()
        saveTask = nil
        device.saveState()
    }

    // MARK: - Automatic repair of the crackling

    func setAutoRepairEnabled(_ on: Bool) {
        autoRepairEnabled = on
        if !demo { UserDefaults.standard.set(on, forKey: "autoRepair") }
        resync.reset()
        resyncTask?.cancel()
    }

    /// Volume and equalizer changes are what makes the base crackle
    private func noteStreamDisturbance(weight: Int = 1) {
        guard autoRepairEnabled, !demo else { return }
        resync.noteChange(weight: weight, at: ProcessInfo.processInfo.systemUptime)
        scheduleResync()
    }

    private func scheduleResync() {
        guard autoRepairEnabled, resync.isDue else { return }
        resyncTask?.cancel()
        resyncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ResyncPolicy.quietTime))
            guard let self, !Task.isCancelled, self.connected, !self.chatMixEnabled else { return }
            // never in the middle of a call: the end of a Discord call, or the next change, tries again
            let inCall = CallMonitor.microphoneInUse(by: self.chatApps + ["com.hnc.Discord"])
            guard self.resync.shouldResync(at: ProcessInfo.processInfo.systemUptime, inCall: inCall) else { return }
            self.resync.reset()
            await self.audio.restartStream(quick: true)
        }
    }

    /// The volume was changed on the base or the headset: read it again once the knob stops
    private func knobTurned() {
        guard Date().timeIntervalSince(volumeSentAt) > 0.5 else { return } // echo of our own change
        noteStreamDisturbance()
        knobTask?.cancel()
        knobTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
            self?.device.send(.readAudio)
        }
    }

    // MARK: - Troubleshooting

    /// Makes the headset and the base connect again, by switching the wireless mode and back.
    /// The mode is never saved, so a power cycle always brings back the user's choice.
    func restartWirelessLink() {
        guard !demo, !relinking, connected, let range = settings.rangeMode else { return }
        relinking = true
        saveNow() // or the temporary mode could be saved with it
        Task {
            device.set(.wirelessMode, range ? 0 : 1, persist: false)
            try? await Task.sleep(for: .seconds(2))
            device.set(.wirelessMode, range ? 1 : 0, persist: false)
            settings.rangeMode = range
            try? await Task.sleep(for: .seconds(1))
            relinking = false
            device.requestAllSettings()
        }
    }

    /// Uses one of the presets stored in the base instead of the custom EQ
    func selectBasePreset(_ index: Int) {
        applyTask?.cancel()
        basePreset = index
        set(.eqPreset, index) { $0.eqPreset = index }
    }

    /// ANC / transparency / off is headset state: no need to save it to flash
    func setNoiseMode(_ mode: NovaSettings.NoiseMode) {
        pendingNoiseMode = settings.headsetConnected == false ? mode : nil
        set(.noiseMode, mode.rawValue, persist: false) { $0.noiseMode = mode }
    }

    /// The headset just powered on: apply the noise mode picked while it was off
    private func applyPendingNoiseMode() {
        guard let mode = pendingNoiseMode else { return }
        pendingNoiseTask?.cancel()
        pendingNoiseTask = Task { [weak self] in
            // give the headset a moment to finish connecting before talking to it
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled, self.pendingNoiseMode == mode else { return }
            self.pendingNoiseMode = nil
            self.setNoiseMode(mode)
            self.device.requestAllSettings()
        }
    }

    func refreshSettings() { device.requestAllSettings() }

    // MARK: - ChatMix

    func setChatMixEnabled(_ on: Bool) {
        chatMixEnabled = on
        if !demo { UserDefaults.standard.set(on, forKey: "chatMixEnabled") }
        applyChatMix()
    }

    func addChatApp(_ bundleID: String) {
        guard !chatApps.contains(bundleID) else { return }
        chatApps.append(bundleID)
        chatAppsChanged()
    }

    func removeChatApp(_ bundleID: String) {
        chatApps.removeAll { $0 == bundleID }
        chatAppsChanged()
    }

    private func chatAppsChanged() {
        if !demo { UserDefaults.standard.set(chatApps, forKey: "chatApps") }
        if #available(macOS 14.2, *) { (chatMixEngine as? ChatMixEngine)?.chatBundleIDs = chatApps }
    }

    /// Turns the dial's ChatMix mode and the audio engine on or off to match the setting
    private func applyChatMix() {
        guard !demo else { return }
        guard #available(macOS 14.2, *) else { return }
        let wanted = chatMixEnabled && connected
        if connected {
            device.set(.sonarIcon, wanted ? 1 : 0, persist: false)
            device.set(.chatMixEnable, wanted ? 1 : 0, persist: false)
        }
        let engine = (chatMixEngine as? ChatMixEngine) ?? ChatMixEngine()
        chatMixEngine = engine
        engine.chatBundleIDs = chatApps
        engine.setLevels(game: chatMixLevels.game, chat: chatMixLevels.chat)
        guard wanted else {
            engine.stop()
            chatMixError = nil
            return
        }
        do {
            try engine.start()
            chatMixError = nil
        } catch ChatMixEngine.EngineError.noDevice {
            chatMixError = String(localized: "The headset is not available as an audio device")
        } catch {
            NSLog("NovaEQ: ChatMix failed: \(error)")
            chatMixError = String(localized: "ChatMix could not start. Check System Settings → Privacy & Security → Screen & System Audio Recording.")
        }
    }

    private func shutDownChatMix() {
        guard chatMixEnabled, connected else { return }
        device.set(.chatMixEnable, 0, persist: false)
        device.set(.sonarIcon, 0, persist: false)
        if #available(macOS 14.2, *) { (chatMixEngine as? ChatMixEngine)?.stop() }
    }

    // MARK: - Sidetone in Discord calls

    func setCallSidetoneEnabled(_ on: Bool) {
        guard !demo else { return }
        callSidetoneEnabled = on
        UserDefaults.standard.set(on, forKey: "callSidetone")
        if on {
            callMonitor.start()
        } else {
            endCallSidetone()
            callMonitor.stop()
        }
    }

    /// Maximum sidetone, not saved to flash: it only lasts for the call
    private func startCallSidetone() {
        guard connected else { return }
        set(.sidetone, 3, persist: false) { $0.sidetone = 3 }
    }

    /// Saved to flash, in case another setting was saved during the call (that stores the sidetone too)
    private func turnOffSidetone() {
        guard connected else { return }
        settings.sidetone = 0
        device.set(.sidetone, 0)
    }

    /// NovaEQ quits or the option is turned off in the middle of a call
    private func endCallSidetone() {
        if callMonitor.inCall { turnOffSidetone() }
    }

    // MARK: - Keyboard volume keys

    func setVolumeKeysEnabled(_ on: Bool) {
        guard !demo else { return }
        volumeKeysEnabled = on
        UserDefaults.standard.set(on, forKey: "volumeKeys")
        if on { volumeKeys.start(prompt: true) } else { volumeKeys.stop() }
    }

    func setVolumeStep(_ step: Int) {
        volumeStep = step
        if !demo { UserDefaults.standard.set(step, forKey: "volumeStep") }
    }

    /// Volume slider in the panel
    func setVolume(_ level: Int) {
        guard connected, level != settings.volumeLevel else { return }
        if !demo { send(.volume, UInt8(BaseVolume.converted(level))) }
        settings.volumeLevel = level
        settings.volumePercent = BaseVolume.percent(level)
        volumeKnownAt = Date()
    }

    private func changeVolume(by steps: Int) {
        let now = Date()
        // steps still waiting for an answer that never came are dropped
        let waiting = pendingVolume.flatMap { now.timeIntervalSince($0.since) < 1 ? $0 : nil }
        pendingVolume = (steps: (waiting?.steps ?? 0) + steps, since: waiting?.since ?? now)
        if now.timeIntervalSince(volumeKnownAt) < 1 {
            applyPendingVolume()
        } else if waiting == nil {
            device.send(.readAudio) // start from the real level, or the volume could jump
        }
    }

    private func applyPendingVolume() {
        guard let pending = pendingVolume, let level = settings.volumeLevel else { return }
        pendingVolume = nil
        guard Date().timeIntervalSince(pending.since) < 1 else { return }
        let target = BaseVolume.adding(pending.steps, to: level)
        if target != level {
            send(.volume, UInt8(BaseVolume.converted(target)))
            settings.volumeLevel = target
            settings.volumePercent = BaseVolume.percent(target)
        }
        volumeKnownAt = Date()
        VolumeHUD.show(percent: BaseVolume.percent(target))
    }

    // MARK: - Battery notification

    func setBatteryAlertEnabled(_ on: Bool) {
        guard !demo else { return }
        batteryAlertEnabled = on
        batteryAlert = BatteryAlert()
        UserDefaults.standard.set(on, forKey: "batteryAlert")
        if on { Notifier.shared.requestPermission() }
    }

    private func checkBattery(_ percent: Int) {
        guard batteryAlertEnabled else { return }
        let charging = settings.headsetStatus == .charging || settings.headsetStatus == .charged
        if batteryAlert.update(percent: percent, charging: charging) {
            Notifier.shared.batteryLow(percent: percent, spare: settings.spareBattery)
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("NovaEQ: could not change open at login: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: - Privato

    private func handleConnection(_ isConnected: Bool) {
        connected = isConnected
        model = isConnected ? device.model : nil
        if isConnected {
            if let basePreset {
                device.set(.eqPreset, UInt8(clamping: basePreset), persist: false)
            } else {
                equalizerSentAt = .distantPast
                applyNow()
            }
            device.requestAllSettings()
            if callMonitor.inCall { startCallSidetone() }
        } else {
            settings = NovaSettings()
        }
        applyChatMix()
    }

    private func handle(_ report: [UInt8]) {
        guard report.count > 1 else { return }
        let headsetWasOn = settings.headsetConnected
        // unsolicited reports have ID 07
        if report[0] == 0x07, report[1] == NovaDevice.Command.volume.rawValue { knobTurned() }
        settings.apply(report: report)
        if headsetWasOn == false, settings.headsetConnected == true { applyPendingNoiseMode() }
        // while it is off, keep showing the mode the user picked, not the base's stale value
        if settings.headsetConnected == false, let pendingNoiseMode { settings.noiseMode = pendingNoiseMode }
        if report[1] == NovaDevice.Command.readWireless.rawValue || report[1] == NovaDevice.Command.battery.rawValue {
            recordBattery()
        }
        if report[1] == NovaDevice.Command.chatMix.rawValue, report.count > 3 {
            chatMixLevels = (game: Int(report[2]), chat: Int(report[3]))
            if #available(macOS 14.2, *) {
                (chatMixEngine as? ChatMixEngine)?.setLevels(game: chatMixLevels.game, chat: chatMixLevels.chat)
            }
        }
        if report[1] == NovaDevice.Command.readAudio.rawValue {
            volumeKnownAt = Date()
            applyPendingVolume()
        }
        // Preset changed on the base knob, by another tool, or our own write echoed back.
        // The base does not always notify it, so the audio status read (polled, and on
        // every panel open) is the reliable source.
        if report[1] == NovaDevice.Command.eqPreset.rawValue, report.count > 2 {
            syncBasePreset(Int(report[2]))
        } else if report[1] == NovaDevice.Command.readAudio.rawValue, let preset = settings.eqPreset {
            syncBasePreset(preset)
        }
        // headset powered on/off or reconnected: read everything again
        if report[1] == NovaDevice.Command.connectionChanged.rawValue { device.requestAllSettings() }
    }

    private func syncBasePreset(_ preset: Int) {
        let value = preset == NovaSettings.customPreset ? nil : preset
        if value != basePreset { basePreset = value } // only stored, never written back to the base
    }

    /// While dragging the sliders, sends the EQ with a short debounce, without writing to flash
    private func scheduleApply() {
        basePreset = nil // moving a slider means "use my custom EQ"
        applyTask?.cancel()
        applyTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self?.applyNow()
        }
        persist()
    }

    private func applyNow() {
        // selecting the custom preset once is enough while the curve is being changed
        let recent = settings.eqPreset == NovaSettings.customPreset && Date().timeIntervalSince(equalizerSentAt) < 2
        if device.setEqualizer(bands, selectPreset: !recent) {
            settings.eqPreset = NovaSettings.customPreset
            equalizerSentAt = Date()
            noteStreamDisturbance(weight: 2)
        }
        persist()
    }

    private func recordBattery() {
        guard settings.headsetConnected == true, let percent = settings.headsetBattery else { return }
        checkBattery(percent)
        let now = Date()
        batteryHistory.append(.init(date: now, percent: percent))
        batteryHistory.removeAll { now.timeIntervalSince($0.date) > 12 * 3600 }
    }

    private func loadDemo() {
        connected = true
        var s = NovaSettings()
        s.headsetConnected = true
        s.headsetBattery = 75
        s.spareBattery = 100
        s.headsetStatus = .discharging
        s.noiseMode = .anc
        s.transparencyLevel = 8
        s.micMuted = false
        s.sidetone = 1
        s.micVolume = 8
        s.micLEDBrightness = 3
        s.highGain = false
        s.volumeLevel = 25
        s.volumePercent = 45
        s.surround = false
        s.eqPreset = 4
        s.rangeMode = true
        s.autoOffMinutes = 30
        s.bluetooth = .connected
        s.bluetoothOnStartup = true
        s.bluetoothCall = 2
        s.oledBrightness = 4
        s.dimTimerMinutes = 5
        s.simpleHomeScreen = false
        settings = s
        chatMixEnabled = true
        chatMixLevels = (game: 100, chat: 64)
        chatApps = AppState.defaultChatApps // never the user's own list: these end up in public screenshots
        userProfiles = [
            EQProfile(name: "Jazz", bands: [3, 2, 1, 0.5, 0, 0, 1, 2, 2.5, 2]),
            EQProfile(name: "Film", bands: [5, 4, 2, 0, -1, 0, 1.5, 2, 1, 0]),
        ]
        selectedID = EQProfile.builtIns[2].id
        bands = EQProfile.builtIns[2].bands
        let now = Date()
        let levels = [100, 100, 100, 87, 87, 87, 87, 75, 75, 75, 75, 75]
        batteryHistory = levels.enumerated().map {
            .init(date: now.addingTimeInterval(Double($0.offset - levels.count) * 1800), percent: $0.element)
        }
    }

    private func persist() {
        guard !demo else { return }
        store.save(.init(profiles: userProfiles, selectedID: selectedID, currentBands: bands))
    }
}
