/// Decides when to reopen the USB audio stream on its own.
///
/// The base can start crackling after many volume or equalizer changes, on any computer, and
/// reopening the stream stops it. That cuts the sound for about half a second, so it is done
/// once, after enough changes, when the user has stopped adjusting.
public struct ResyncPolicy {
    /// Changes since the last time the stream was opened
    public static let threshold = 10
    /// Seconds without changes before acting
    public static let quietTime = 1.5

    private var changes = 0
    private var lastChange = 0.0

    public init() {}

    public mutating func noteChange(weight: Int = 1, at time: Double) {
        changes += weight
        lastChange = time
    }

    public var isDue: Bool { changes >= Self.threshold }

    public func shouldResync(at time: Double, inCall: Bool) -> Bool {
        isDue && !inCall && time - lastChange >= Self.quietTime - 0.05
    }

    public mutating func reset() { changes = 0 }
}
