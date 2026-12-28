import XCTest
@testable import NovaCore

final class ResyncTests: XCTestCase {
    func testAFewChangesNeverCutTheSound() {
        var p = ResyncPolicy()
        for i in 0..<9 { p.noteChange(at: Double(i)) }
        XCTAssertFalse(p.shouldResync(at: 100, inCall: false))
    }

    func testWaitsForTheUserToStop() {
        var p = ResyncPolicy()
        for i in 0..<10 { p.noteChange(at: Double(i) * 0.1) }
        XCTAssertFalse(p.shouldResync(at: 1.5, inCall: false))
        XCTAssertTrue(p.shouldResync(at: 2.4, inCall: false))
        p.reset()
        XCTAssertFalse(p.shouldResync(at: 10, inCall: false))
    }

    func testWaitsForTheEndOfACall() {
        var p = ResyncPolicy()
        for _ in 0..<5 { p.noteChange(weight: 2, at: 0) }
        XCTAssertFalse(p.shouldResync(at: 5, inCall: true))
        XCTAssertTrue(p.shouldResync(at: 5, inCall: false))
    }
}
