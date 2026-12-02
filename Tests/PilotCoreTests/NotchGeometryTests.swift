import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import PilotCore

final class NotchGeometryTests: XCTestCase {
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
