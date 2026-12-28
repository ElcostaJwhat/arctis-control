import CoreAudio
import Foundation

/// The headset as macOS sees it: mute, and restarting its audio stream
@MainActor
final class HeadsetAudio: ObservableObject {
    @Published private(set) var muted = false
    @Published private(set) var restarting = false

    private var device = AudioObjectID(kAudioObjectUnknown)
    private var muteListener: AudioObjectPropertyListenerBlock?
    private var devicesListener: AudioObjectPropertyListenerBlock?

    func start() {
        guard devicesListener == nil else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.attach() }
        }
        devicesListener = block
        var address = Self.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        attach()
    }

    func setMuted(_ on: Bool) {
        guard device != kAudioObjectUnknown else { return }
        if Self.setMute(device, on) { muted = on }
    }

    /// Closes and reopens the USB audio stream by switching the sample size and back.
    /// Mute is put back as it was. `quick` switches only once: the sound is cut for about half a
    /// second instead of two, and the stream stays in the other size (16 or 24 bit, both fine).
    func restartStream(quick: Bool = false) async {
        guard !restarting, device != kAudioObjectUnknown,
              let stream = Self.objects(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).first,
              let original = Self.format(stream),
              let other = Self.formats(stream).first(where: {
                  $0.mBitsPerChannel != original.mBitsPerChannel && $0.mSampleRate == original.mSampleRate
              }) else { return }
        restarting = true
        let device = self.device, wasMuted = Self.isMuted(device)
        let switched = Self.setFormat(stream, other)
        if switched, !quick { try? await Task.sleep(for: .seconds(1)) }
        // a second try, so a busy device is never left in the other format
        if !quick, !Self.setFormat(stream, original) {
            try? await Task.sleep(for: .seconds(1))
            if !Self.setFormat(stream, original) { NSLog("NovaEQ: could not restore the audio format") }
        }
        try? await Task.sleep(for: .seconds(quick ? 0.8 : 0.5))
        if Self.isMuted(device) != wasMuted { _ = Self.setMute(device, wasMuted) }
        muted = wasMuted
        restarting = false
    }

    private func attach() {
        let found = Self.objects(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices).first {
            Self.name($0).contains("Arctis Nova Pro")
                && !Self.objects($0, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).isEmpty
        } ?? AudioObjectID(kAudioObjectUnknown)
        guard found != device else { return }
        var address = Self.address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
        if let muteListener, device != kAudioObjectUnknown {
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, muteListener)
        }
        muteListener = nil
        device = found
        muted = found != kAudioObjectUnknown && Self.isMuted(found)
        guard found != kAudioObjectUnknown else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, !self.restarting else { return }
                self.muted = Self.isMuted(self.device)
            }
        }
        muteListener = block
        AudioObjectAddPropertyListenerBlock(found, &address, .main, block)
    }

    // MARK: - Core Audio helpers

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func objects(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var address = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &list) == noErr ? list : []
    }

    private static func name(_ object: AudioObjectID) -> String {
        var address = address(kAudioObjectPropertyName)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return "" }
        return value?.takeRetainedValue() as String? ?? ""
    }

    private static func isMuted(_ device: AudioObjectID) -> Bool {
        var address = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func setMute(_ device: AudioObjectID, _ on: Bool) -> Bool {
        var address = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
        var value: UInt32 = on ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    private static func format(_ stream: AudioObjectID) -> AudioStreamBasicDescription? {
        var address = address(kAudioStreamPropertyPhysicalFormat)
        var value = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        return AudioObjectGetPropertyData(stream, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func setFormat(_ stream: AudioObjectID, _ format: AudioStreamBasicDescription) -> Bool {
        var address = address(kAudioStreamPropertyPhysicalFormat)
        var value = format
        let size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        return AudioObjectSetPropertyData(stream, &address, 0, nil, size, &value) == noErr
    }

    private static func formats(_ stream: AudioObjectID) -> [AudioStreamBasicDescription] {
        var address = address(kAudioStreamPropertyAvailablePhysicalFormats)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(stream, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioStreamRangedDescription](repeating: .init(),
                                                  count: Int(size) / MemoryLayout<AudioStreamRangedDescription>.size)
        return AudioObjectGetPropertyData(stream, &address, 0, nil, &size, &list) == noErr ? list.map(\.mFormat) : []
    }
}
