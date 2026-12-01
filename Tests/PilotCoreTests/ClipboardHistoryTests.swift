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

    func testTogglingSearchMatchesLeavesHiddenSelectionUntouched() {
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        var history = ClipboardHistory(now: time)
        for text in ["Visible entry 1", "Visible entry 2", "Hidden third entry"] {
            XCTAssertTrue(history.record(text, at: time))
        }
        let matches = Set(history.matching("visible").map(\.id))
        let hidden = Set(history.matching("third").map(\.id))
        let start = hidden.union(matches.prefix(1))
        let all = ClipboardHistory.togglingVisibleSelection(matches, in: start)
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(ClipboardHistory.togglingVisibleSelection(matches, in: all), hidden)
        XCTAssertEqual(ClipboardHistory.togglingVisibleSelection([], in: all), all)
        XCTAssertEqual(history.clips.count, 3, "selection alone must not delete entries")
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
