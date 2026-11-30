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
        XCTAssertEqual(access.apply(0.5, from: reading), .changed(OutputVolumeReading(device: 3, level: 0.25)!))
        XCTAssertTrue(writes.isEmpty)
    }

    @MainActor
    func testDisplayedLevelIsActualReadback() {
        var level = 0.25
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: 2, level: level) },
                                       writeLevel: { _, _ in level = 0.48; return true })
        let reading = access.read()!
        XCTAssertEqual(access.apply(.nan, from: reading), .unavailable)
        XCTAssertEqual(level, 0.25)
        XCTAssertEqual(access.apply(0.5, from: reading), .applied(OutputVolumeReading(device: 2, level: 0.48)!))
    }

    @MainActor
    func testNewSystemLevelIsNotOverwrittenOnTheSameDevice() {
        var level = 0.25
        var writes = 0
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: 2, level: level) },
                                       writeLevel: { _, value in writes += 1; level = value; return true })
        let original = access.read()!
        level = 0.65
        let current = OutputVolumeReading(device: 2, level: 0.65)!
        XCTAssertEqual(access.apply(0.5, from: original), .changed(current))
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(level, 0.65)
        XCTAssertEqual(access.apply(0.5, from: current), .applied(OutputVolumeReading(device: 2, level: 0.5)!))
        XCTAssertEqual(writes, 1)
    }
}
