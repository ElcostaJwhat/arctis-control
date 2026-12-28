/// Turns "is the app using the microphone?" samples into call started / call ended events.
public struct CallTracker {
    /// Idle samples in a row before a call counts as ended: switching channel
    /// closes the microphone for a moment
    public static let idleSamplesToEnd = 3

    public private(set) var inCall = false
    private var idleSamples = 0

    public init() {}

    /// Returns the new state when it changes, nil otherwise
    public mutating func update(microphoneInUse: Bool) -> Bool? {
        if microphoneInUse {
            idleSamples = 0
            guard !inCall else { return nil }
            inCall = true
            return true
        }
        guard inCall else { return nil }
        idleSamples += 1
        guard idleSamples >= Self.idleSamplesToEnd else { return nil }
        idleSamples = 0
        inCall = false
        return false
    }
}
