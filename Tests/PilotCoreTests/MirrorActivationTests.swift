import XCTest
@testable import PilotCore

final class MirrorActivationTests: XCTestCase {
    func testClosingInvalidatesPendingCameraPermission() {
        let lease = MirrorActivation()
        let pending = lease.begin()
        XCTAssertTrue(lease.isCurrent(pending))
        lease.invalidate()
        XCTAssertFalse(lease.isCurrent(pending))
    }

    func testASeparateTapDoesNotRevalidateStaleStart() {
        let lease = MirrorActivation()
        let first = lease.begin()
        lease.invalidate()
        let second = lease.begin()
        XCTAssertFalse(lease.isCurrent(first))
        XCTAssertTrue(lease.isCurrent(second))
    }
}
