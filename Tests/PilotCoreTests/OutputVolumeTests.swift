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
        XCTAssertEqual(access.apply(0.5, from: reading), .applied(OutputVolumeReading(device: 2, level: 0.48)!, previous: reading))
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
        XCTAssertEqual(access.apply(0.5, from: current), .applied(OutputVolumeReading(device: 2, level: 0.5)!, previous: current))
        XCTAssertEqual(writes, 1)
    }

    @MainActor
    func testRestorePreservesExactOriginalLevelAndRefusesNewerChanges() {
        let original = OutputVolumeReading(device: 2, level: 0.3750000298023224)!
        var level = original.level
        var device = original.device
        var writes: [Double] = []
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: device, level: level) },
                                       writeLevel: { _, value in writes.append(value); level = value; return true })
        let applied = OutputVolumeReading(device: 2, level: 0.32)!
        XCTAssertEqual(access.apply(applied.level, from: original), .applied(applied, previous: original))
        XCTAssertEqual(access.restore(original, from: applied), .applied(original, previous: applied))
        XCTAssertEqual(writes, [0.32, original.level])
        XCTAssertEqual(access.read(), original)
        XCTAssertEqual(access.apply(applied.level, from: original), .applied(applied, previous: original))
        level = 0.321  // even a less-than-half-percent external adjustment must not be overwritten
        XCTAssertEqual(access.restore(original, from: applied), .changed(OutputVolumeReading(device: 2, level: 0.321)!))
        device = 3
        level = applied.level
        XCTAssertEqual(access.restore(original, from: applied), .changed(OutputVolumeReading(device: 3, level: applied.level)!))
        XCTAssertEqual(writes.count, 3)
    }

    @MainActor
    func testApplyReportsActualPreviousReadEvenForSmallLevelDrift() {
        var level = 0.3750000298023224
        let shown = OutputVolumeReading(device: 2, level: 0.375)!
        let original = OutputVolumeReading(device: 2, level: level)!
        let access = OutputVolumeAccess(readCurrent: { OutputVolumeReading(device: 2, level: level) },
                                       writeLevel: { _, value in level = value; return true })
        let applied = OutputVolumeReading(device: 2, level: 0.32)!
        XCTAssertEqual(access.apply(applied.level, from: shown), .applied(applied, previous: original))
    }
}
