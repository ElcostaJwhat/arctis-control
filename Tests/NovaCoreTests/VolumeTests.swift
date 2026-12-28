import XCTest
@testable import NovaCore

final class VolumeTests: XCTestCase {
    func testDecodesVolumeKeysOnly() {
        XCTAssertEqual(VolumeKey(data1: 0x0000_0A00).map { [$0.up, $0.pressed] }, [true, true])
        XCTAssertEqual(VolumeKey(data1: 0x0001_0A01).map { [$0.up, $0.pressed] }, [false, true]) // key repeat
        XCTAssertEqual(VolumeKey(data1: 0x0001_0B00).map { [$0.up, $0.pressed] }, [false, false])
        XCTAssertNil(VolumeKey(data1: 0x0007_0A00)) // mute
        XCTAssertNil(VolumeKey(data1: 0x0010_0A00)) // play
    }

    func testVolumeStaysInRange() {
        XCTAssertEqual(BaseVolume.adding(3, to: 20), 23)
        XCTAssertEqual(BaseVolume.adding(-3, to: 1), 0)
        XCTAssertEqual(BaseVolume.adding(3, to: 55), 56)
    }

    func testEveryStepStaysInRange() {
        XCTAssertTrue(BaseVolume.steps.contains(BaseVolume.defaultStep))
        for step in BaseVolume.steps {
            XCTAssertEqual(BaseVolume.adding(step, to: 20), 20 + step)
            XCTAssertEqual(BaseVolume.adding(-step, to: 20), 20 - step)
            XCTAssertEqual(BaseVolume.adding(step, to: 56), 56)
            XCTAssertEqual(BaseVolume.adding(-step, to: 0), 0)
        }
    }

    func testBaseStoresAnAttenuation() {
        XCTAssertEqual(BaseVolume.converted(0), 56)
        XCTAssertEqual(BaseVolume.converted(56), 0)
        // one press up: louder, so one less on the base
        XCTAssertEqual(BaseVolume.converted(BaseVolume.adding(1, to: BaseVolume.converted(20))), 19)
    }

    /// Reply captured from a real Nova Pro Wireless
    func testReadsVolumeFromAudioStatus() {
        var s = NovaSettings()
        s.apply(report: [0x06, 0x20, 0x00, 0x14, 0x02, 0x00, 0x04, 0x1C, 0x1A, 0x17, 0x14, 0x11, 0x11, 0x14, 0x17,
                         0x1A, 0x1B, 0x0A, 0x00, 0x01])
        XCTAssertEqual(s.volumeLevel, 36) // attenuation 20 of 56
        XCTAssertEqual(s.volumePercent, 64)
        XCTAssertEqual(s.sidetone, 0)
    }
}
