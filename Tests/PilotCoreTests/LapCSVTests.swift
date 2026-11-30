import XCTest
@testable import PilotCore

final class LapCSVTests: XCTestCase {
    func testStandardFormatPreservesColumnNamesAndDotDecimal() {
        let splits: [Duration] = [.milliseconds(2125), .milliseconds(3625), .milliseconds(6125)]
        XCTAssertEqual(LapCSVFormat.standard.export(splits),
            "lap,lap_seconds,total_seconds,best_lap\r\n1,2.125,2.125,0\r\n2,1.500,3.625,1\r\n3,2.500,6.125,0\r\n")
    }

    func testGermanExcelHasBOMAndSemicolonAndMarksFirstFastestTie() {
        let splits: [Duration] = [.milliseconds(1250), .milliseconds(2500)]
        XCTAssertEqual(LapCSVFormat.germanExcel.export(splits),
            "\u{FEFF}Runde;Rundenzeit_Sekunden;Gesamtzeit_Sekunden;Beste_Runde\r\n1;1,250;1,250;1\r\n2;1,250;2,500;0\r\n")
    }

    func testEmptyExportsDoNotCreateAHeaderOnlyFile() {
        XCTAssertNil(LapCSVFormat.standard.export([]))
        XCTAssertNil(LapCSVFormat.germanExcel.export([]))
    }
}
