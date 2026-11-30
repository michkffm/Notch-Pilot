import XCTest
@testable import PilotCore

final class OutputVolumeTests: XCTestCase {
    @MainActor
    func testChangingOutputDeviceAvoidsWritingToEitherDevice() {
        var output: UInt32 = 2
        var writes: [UInt32] = []
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: output, level: 0.25) },
                                       writeLevel: { id, _ in writes.append(id); return true })
        let reading = access.read()!
        output = 3
        XCTAssertNil(access.apply(0.5, from: reading))
        XCTAssertTrue(writes.isEmpty)
    }

    @MainActor
    func testDisplayedLevelIsActualReadback() {
        var level = 0.25
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: 2, level: level) },
                                       writeLevel: { _, _ in level = 0.48; return true })
        let reading = access.read()!
        XCTAssertNil(access.apply(.nan, from: reading))
        XCTAssertEqual(level, 0.25)
        XCTAssertEqual(access.apply(0.5, from: reading)?.level, 0.48)
    }
}
