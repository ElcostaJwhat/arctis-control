/// Decides when to tell the user to swap the headset battery.
///
/// Lithium-ion cells wear faster when they are run down to empty, so the alert comes at 25%.
/// The headset reports its level in steps of 12.5%, so 25% is two steps above empty.
public struct BatteryAlert {
    public static let threshold = 25

    private var lowReadings = 0
    private var notified = false

    public init() {}

    /// Feeds one reading; true when the alert must be shown. It fires once per discharge, after
    /// two low readings in a row (a single one can be a glitch while the headset connects).
    public mutating func update(percent: Int, charging: Bool) -> Bool {
        guard percent <= Self.threshold, !charging else {
            lowReadings = 0
            notified = false
            return false
        }
        lowReadings += 1
        guard lowReadings >= 2, !notified else { return false }
        notified = true
        return true
    }
}
