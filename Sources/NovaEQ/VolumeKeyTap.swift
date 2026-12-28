import AppKit
import ApplicationServices
import CoreAudio
import NovaCore

/// Catches the keyboard volume keys while the headset is the Mac's output: the base has no
/// volume control macOS can use, so without this the keys do nothing.
/// Needs the Accessibility permission. Only media key events are received, never typing.
@MainActor
final class VolumeKeyTap: ObservableObject {
    /// False while macOS has not granted the Accessibility permission
    @Published private(set) var authorized = AXIsProcessTrusted()

    var onKey: ((_ up: Bool) -> Void)?
    var shouldHandle: (() -> Bool)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retry: Timer?

    func start(prompt: Bool) {
        guard tap == nil else { return }
        if prompt { requestPermission() }
        if !install(), retry == nil {
            // the permission can be granted at any time in System Settings
            retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.install() }
            }
        }
    }

    func stop() {
        retry?.invalidate()
        retry = nil
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        authorized = AXIsProcessTrustedWithOptions(options)
    }

    private func install() -> Bool {
        let trusted = AXIsProcessTrusted()
        if trusted != authorized { authorized = trusted }
        guard trusted else { return false }
        let systemDefined: CGEventMask = 1 << 14 // NX_SYSDEFINED
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: systemDefined,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let handled = MainActor.assumeIsolated {
                    Unmanaged<VolumeKeyTap>.fromOpaque(context).takeUnretainedValue().handle(type, event)
                }
                return handled ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        retry?.invalidate()
        retry = nil
        return true
    }

    /// True when the event was a volume key for the headset, and must not reach macOS
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8,
              let key = VolumeKey(data1: ns.data1), shouldHandle?() == true, Self.headsetIsOutput() else { return false }
        if key.pressed {
            onKey?(key.up)
        }
        return true
    }

    /// With another output (speakers, AirPods…) the keys keep working as usual
    private static func headsetIsOutput() -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
        else { return false }
        address.mSelector = kAudioObjectPropertyName
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return false }
        return (name?.takeRetainedValue() as String?)?.contains("Arctis Nova Pro") == true
    }
}
