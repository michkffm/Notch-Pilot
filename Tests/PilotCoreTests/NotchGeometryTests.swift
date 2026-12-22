import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import PilotCore

final class NotchGeometryTests: XCTestCase {
    func testLiveCountdownOnlySupportsRunningAndPausedTimers() {
        XCTAssertFalse(NotchGeometry.supportsLiveCountdown(.idle))
        XCTAssertTrue(NotchGeometry.supportsLiveCountdown(.running))
        XCTAssertTrue(NotchGeometry.supportsLiveCountdown(.paused))
        XCTAssertFalse(NotchGeometry.supportsLiveCountdown(.finished))
    }

    func testHousingUsesMeasuredGapInGlobalScreenCoordinates() {
        let screen = CGRect(x: -1512, y: 120, width: 1512, height: 982)
        let left = CGRect(x: -1512, y: 1064, width: 650, height: 38)
        let right = CGRect(x: -660, y: 1064, width: 660, height: 38)

        XCTAssertEqual(NotchGeometry.housing(screen: screen, topInset: 38,
                                             topLeft: left, topRight: right),
                       CGRect(x: -862, y: 1064, width: 202, height: 38))
    }

    func testNoHousingWhenTopAreaIsUnobscuredOrIncomplete() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let left = CGRect(x: 0, y: 870, width: 600, height: 30)
        let right = CGRect(x: 840, y: 870, width: 600, height: 30)

        XCTAssertNil(NotchGeometry.housing(screen: screen, topInset: 0,
                                           topLeft: left, topRight: right))
        XCTAssertNil(NotchGeometry.housing(screen: screen, topInset: 30,
                                           topLeft: left, topRight: nil))
        XCTAssertNil(NotchGeometry.housing(screen: screen, topInset: 30,
                                           topLeft: nil, topRight: right))
    }

    func testCompactPreviewFollowsAsymmetricHardwareNotScreenCenter() {
        let housing = CGRect(x: -862, y: 1064, width: 202, height: 38)
        let visible = CGRect(x: -1470, y: 148, width: 1470, height: 916)

        let frame = NotchGeometry.compactPreviewFrame(housing: housing, visibleFrame: visible)
        XCTAssertEqual(frame, CGRect(x: -872, y: 1024, width: 222, height: 36))
        XCTAssertEqual(frame?.midX, housing.midX)
    }

    func testCompactPreviewStaysBelowMenuBarEvenWhenVisibleFrameIsTaller() {
        let housing = CGRect(x: 600, y: 870, width: 240, height: 30)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        XCTAssertEqual(NotchGeometry.compactPreviewFrame(housing: housing, visibleFrame: screen)?.maxY, 866)

        let lowerVisible = CGRect(x: 0, y: 0, width: 1440, height: 852)
        XCTAssertEqual(NotchGeometry.compactPreviewFrame(housing: housing, visibleFrame: lowerVisible)?.maxY, 848)
    }

    func testCompactPreviewDoesNotShiftAwayFromHousingOrClip() {
        let housing = CGRect(x: 600, y: 870, width: 240, height: 30)
        for visible in [
            CGRect(x: 595, y: 0, width: 500, height: 870),
            CGRect(x: 0, y: 835, width: 1440, height: 35),
            CGRect(x: -1440, y: 0, width: 1440, height: 870),
            CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 870),
        ] {
            XCTAssertNil(NotchGeometry.compactPreviewFrame(housing: housing, visibleFrame: visible))
        }
        XCTAssertNil(NotchGeometry.compactPreviewFrame(housing: .zero, visibleFrame: .zero))
    }

    func testMalformedAreaDoesNotProduceAnOverlayAnchor() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let validRight = CGRect(x: 840, y: 870, width: 600, height: 30)

        for left in [
            CGRect(x: 0, y: 870, width: 840, height: 30),
            CGRect(x: 0, y: 871, width: 600, height: 29),
            CGRect(x: 40, y: 870, width: 600, height: 30),
            CGRect(x: 0, y: 870, width: 50, height: 30),
            CGRect(x: 0, y: 870, width: CGFloat.infinity, height: 30),
        ] {
            XCTAssertNil(NotchGeometry.housing(screen: screen, topInset: 30,
                                               topLeft: left, topRight: validRight))
        }
        XCTAssertNil(NotchGeometry.housing(screen: screen, topInset: .nan,
                                           topLeft: .zero, topRight: validRight))
    }
}
