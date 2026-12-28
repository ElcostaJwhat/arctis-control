/// Limits how often the same setting is sent to the base. Dragging a slider or holding a key
/// produces dozens of values per second; only the latest one matters.
public struct CommandThrottle {
    public static let interval = 0.06

    private var lastSent: [UInt8: Double] = [:]
    private var pending: [UInt8: UInt8] = [:]

    public init() {}

    public enum Action: Equatable { case send, scheduleFlush, wait }

    /// What to do with a new value at `time` (seconds)
    public mutating func submit(_ command: UInt8, _ value: UInt8, at time: Double) -> Action {
        if pending[command] != nil {
            pending[command] = value
            return .wait
        }
        if let last = lastSent[command], time - last < Self.interval {
            pending[command] = value
            return .scheduleFlush
        }
        lastSent[command] = time
        return .send
    }

    /// The latest waiting value, to be sent now
    public mutating func flush(_ command: UInt8, at time: Double) -> UInt8? {
        guard let value = pending.removeValue(forKey: command) else { return nil }
        lastSent[command] = time
        return value
    }
}
