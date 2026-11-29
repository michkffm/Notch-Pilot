import Foundation
import XCTest
@testable import PilotCore

final class ClipboardHistoryTests: XCTestCase {
    func testStoresOneThousandDistinctEntriesAndDropsOldest() {
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        var history = ClipboardHistory(now: time)
        for item in 1...1_001 {
            XCTAssertTrue(history.record("Synthetic entry \(item)", at: time.addingTimeInterval(Double(item))))
        }
        XCTAssertEqual(history.clips.count, 1_000)
        XCTAssertEqual(history.clips.first?.text, "Synthetic entry 1001")
        XCTAssertEqual(history.clips.last?.text, "Synthetic entry 2")
    }

    func testOnlySelectedEntriesAreReturnedOrRemoved() {
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        var history = ClipboardHistory(now: time)
        for item in ["Erster Test", "Zweiter Test", "Dritter Test"] {
            XCTAssertTrue(history.record(item, at: time))
        }
        let marked = Set(history.matching("ZWEITER").map(\.id))
        XCTAssertEqual(history.selected(marked).map(\.text), ["Zweiter Test"])
        history.remove(marked)
        XCTAssertEqual(history.clips.map(\.text), ["Dritter Test", "Erster Test"])
    }

    func testDuplicateReusesIdentifierAndPrivateMarkersAreIgnored() {
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        var history = ClipboardHistory(now: time)
        XCTAssertTrue(ClipboardHistory.allowsCapture(from: ["public.utf8-plain-text"]))
        XCTAssertFalse(ClipboardHistory.allowsCapture(from: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        XCTAssertFalse(ClipboardHistory.allowsCapture(from: ["com.agilebits.onepassword"]))
        XCTAssertFalse(history.record(String(repeating: "x", count: ClipboardHistory.byteLimitPerClip + 1), at: time))
        XCTAssertTrue(history.record("keep leading whitespace ", at: time))
        let id = history.clips.first?.id
        XCTAssertTrue(history.record("keep leading whitespace ", at: time.addingTimeInterval(2)))
        XCTAssertEqual(history.clips.count, 1)
        XCTAssertEqual(history.clips.first?.id, id)
        XCTAssertTrue(history.prune(at: time.addingTimeInterval(ClipboardHistory.retention + 3)))
        XCTAssertTrue(history.clips.isEmpty)
    }
}
