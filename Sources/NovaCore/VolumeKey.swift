/// Volume keys of a Mac keyboard, decoded from a "system defined" event (subtype 8).
public struct VolumeKey: Equatable {
    public let up: Bool
    public let pressed: Bool

    /// Nil for every other media key, mute included: macOS already handles mute for the headset
    public init?(data1: Int) {
        switch (data1 & 0xFFFF_0000) >> 16 {
        case 0: up = true   // NX_KEYTYPE_SOUND_UP
        case 1: up = false  // NX_KEYTYPE_SOUND_DOWN
        default: return nil
        }
        pressed = (data1 & 0xFF00) >> 8 == 0x0A
    }
}

public enum BaseVolume {
    public static let maximum = 56
    /// Notches per key press the user can choose from
    public static let steps = 1...10
    public static let defaultStep = 1

    /// The base stores an attenuation (0 = loudest, 56 = silent); levels here go the usual way,
    /// 0 = silent. The same conversion works in both directions.
    public static func converted(_ value: Int) -> Int { maximum - min(max(value, 0), maximum) }

    public static func adding(_ steps: Int, to level: Int) -> Int { min(max(level + steps, 0), maximum) }
    public static func percent(_ level: Int) -> Int { Int((Double(min(level, maximum)) / Double(maximum) * 100).rounded()) }
}
