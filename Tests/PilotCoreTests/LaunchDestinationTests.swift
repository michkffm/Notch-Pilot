import XCTest
@testable import PilotCore

final class LaunchDestinationTests: XCTestCase {
    func testRegularLaunchDoesNotOpenAWindow() {
        XCTAssertEqual(LaunchDestination(arguments: []), .menuBar)
        XCTAssertEqual(LaunchDestination(arguments: ["--unrelated", "--dashboard-extra"]), .menuBar)
    }

    func testExplicitDashboardAndExistingFileShelfOptions() {
        XCTAssertEqual(LaunchDestination(arguments: ["--dashboard"]), .dashboard)
        XCTAssertEqual(LaunchDestination(arguments: ["--file-shelf"]), .fileShelf)
    }

    func testAtMostOneAuxiliaryWindowOpensAtLaunch() {
        XCTAssertEqual(LaunchDestination(arguments: ["--file-shelf", "--dashboard"]), .fileShelf)
        XCTAssertEqual(LaunchDestination(arguments: ["--other", "--dashboard", "--file-shelf"]), .dashboard)
    }
}
