import XCTest
@testable import NovaCore

final class AutomationTests: XCTestCase {
    func testBatteryAlertFiresOncePerDischarge() {
        var alert = BatteryAlert()
        let fired = [50, 38, 25, 25, 25, 13, 0].map { alert.update(percent: $0, charging: false) }
        XCTAssertEqual(fired, [false, false, false, true, false, false, false])
        XCTAssertFalse(alert.update(percent: 100, charging: false)) // swapped
        XCTAssertFalse(alert.update(percent: 25, charging: false))
        XCTAssertTrue(alert.update(percent: 25, charging: false))
    }

    func testBatteryAlertIgnoresGlitchesAndCharging() {
        var alert = BatteryAlert()
        XCTAssertFalse(alert.update(percent: 0, charging: false))
        XCTAssertFalse(alert.update(percent: 88, charging: false))
        XCTAssertFalse(alert.update(percent: 13, charging: true))
        XCTAssertFalse(alert.update(percent: 13, charging: true))
    }

    func testCallStartsAtOnceAndEndsAfterAPause() {
        var call = CallTracker()
        XCTAssertNil(call.update(microphoneInUse: false))
        XCTAssertEqual(call.update(microphoneInUse: true), true)
        XCTAssertNil(call.update(microphoneInUse: false)) // channel switch
        XCTAssertNil(call.update(microphoneInUse: true))
        XCTAssertNil(call.update(microphoneInUse: false))
        XCTAssertNil(call.update(microphoneInUse: false))
        XCTAssertEqual(call.update(microphoneInUse: false), false)
        XCTAssertNil(call.update(microphoneInUse: false))
    }
}
