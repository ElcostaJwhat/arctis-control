import XCTest
@testable import NovaCore

final class ThrottleTests: XCTestCase {
    func testKeepsOnlyTheLatestValueOfABurst() {
        var t = CommandThrottle()
        XCTAssertEqual(t.submit(0x25, 20, at: 0), .send)
        XCTAssertEqual(t.submit(0x25, 19, at: 0.01), .scheduleFlush)
        XCTAssertEqual(t.submit(0x25, 18, at: 0.02), .wait)
        XCTAssertEqual(t.flush(0x25, at: 0.07), 18)
        XCTAssertNil(t.flush(0x25, at: 0.08))
        XCTAssertEqual(t.submit(0x25, 17, at: 0.2), .send)
    }

    func testCommandsAreIndependent() {
        var t = CommandThrottle()
        XCTAssertEqual(t.submit(0x25, 20, at: 0), .send)
        XCTAssertEqual(t.submit(0x39, 1, at: 0), .send)
    }
}
