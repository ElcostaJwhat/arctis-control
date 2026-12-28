import CoreAudio
import Foundation
import NovaCore

/// Detects Discord calls: Discord keeps the microphone open while in a call.
/// It only asks Core Audio which processes are using an input; no audio is captured
/// and no permission is needed.
@MainActor
final class CallMonitor {
    /// Also matches Discord PTB / Canary and the helper processes
    private static let bundlePrefix = "com.hnc.Discord"

    var onChange: ((Bool) -> Void)?
    var inCall: Bool { tracker.inCall }

    private var tracker = CallTracker()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        tracker = CallTracker()
    }

    private func poll() {
        if let change = tracker.update(microphoneInUse: Self.discordUsesMicrophone()) { onChange?(change) }
    }

    static func discordUsesMicrophone() -> Bool { microphoneInUse(by: [bundlePrefix]) }

    /// True when one of these apps (bundle ID prefixes) is using a microphone
    static func microphoneInUse(by prefixes: [String]) -> Bool {
        processes().contains { process in
            guard let bundle = bundleID(process), prefixes.contains(where: bundle.hasPrefix) else { return false }
            return isRunningInput(process)
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func processes() -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &list) == noErr else { return [] }
        return Array(list.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func isRunningInput(_ process: AudioObjectID) -> Bool {
        var address = address(kAudioProcessPropertyIsRunningInput)
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &running) == noErr && running != 0
    }

    private static func bundleID(_ process: AudioObjectID) -> String? {
        var address = address(kAudioProcessPropertyBundleID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
