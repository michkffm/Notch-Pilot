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

    func testRestoringHistoryKeepsRecentDistinctEntriesInOrder() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let newest = ClipboardClip(text: "Duplicate", copiedAt: now)
        let older = ClipboardClip(text: "Duplicate", copiedAt: now.addingTimeInterval(-2))
        let unique = ClipboardClip(text: "Independent", copiedAt: now.addingTimeInterval(-1))
        let blank = ClipboardClip(text: "  ", copiedAt: now)
        let expired = ClipboardClip(text: "Expired", copiedAt: now.addingTimeInterval(-ClipboardHistory.retention))
        let restored = ClipboardHistory(clips: [older, expired, newest, blank, unique], now: now)
        XCTAssertEqual(restored.clips, [newest, unique])
    }

    func testExportSelectionRequiresEveryOriginalIDToStillBeFresh() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let old = ClipboardClip(text: "Selected old", copiedAt: start)
        let new = ClipboardClip(text: "Selected new", copiedAt: start.addingTimeInterval(10))
        let ignored = ClipboardClip(text: "Unselected", copiedAt: new.copiedAt)
        var history = ClipboardHistory(clips: [old, new, ignored], now: new.copiedAt)
        let ids: Set<UUID> = [old.id, new.id]
        let expiry = start.addingTimeInterval(ClipboardHistory.retention)
        XCTAssertEqual(history.exportSelection(ids, at: expiry.addingTimeInterval(-1))?.map(\.text),
                       ["Selected new", "Selected old"])
        XCTAssertNil(history.exportSelection(ids, at: expiry))
        XCTAssertEqual(history.clips.count, 3, "An overdue cleanup cannot bypass export validation")
        XCTAssertEqual(history.exportSelection([new.id], at: expiry), [new])
        history.remove([new.id])
        XCTAssertNil(history.exportSelection(ids, at: new.copiedAt))
        XCTAssertNil(history.exportSelection([], at: new.copiedAt))
    }

    func testCopyLookupRejectsExpiredAndRemovedRowsBeforeAnyPrune() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let expiry = start.addingTimeInterval(ClipboardHistory.retention)
        let old = ClipboardClip(text: "Old sample", copiedAt: start)
        let recent = ClipboardClip(text: "Recent sample", copiedAt: start.addingTimeInterval(10))
        var history = ClipboardHistory(clips: [old, recent], now: recent.copiedAt)
        XCTAssertEqual(history.availableClip(old.id, at: expiry.addingTimeInterval(-1)), old)
        XCTAssertNil(history.availableClip(old.id, at: expiry))
        XCTAssertEqual(history.clips.count, 2, "The stale row has not yet been pruned")
        XCTAssertEqual(history.availableClip(recent.id, at: expiry), recent)
        history.remove([recent.id])
        XCTAssertNil(history.availableClip(recent.id, at: expiry))
    }

    func testRecopyAtExpiryDoesNotReviveAStaleSelection() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let expiry = start.addingTimeInterval(ClipboardHistory.retention)
        let old = ClipboardClip(text: "Synthetic selection", copiedAt: start)
        var history = ClipboardHistory(clips: [old], now: start)
        XCTAssertNotNil(history.exportSelection([old.id], at: expiry.addingTimeInterval(-1)))
        XCTAssertTrue(history.record(old.text, at: expiry))
        let replacement = try XCTUnwrap(history.clips.first)
        XCTAssertEqual(history.clips, [replacement])
        XCTAssertNotEqual(replacement.id, old.id)
        XCTAssertEqual(replacement.copiedAt, expiry)
        XCTAssertNil(history.exportSelection([old.id], at: expiry))
        history.remove([old.id])
        XCTAssertEqual(history.exportSelection([replacement.id], at: expiry), [replacement])
    }

    func testFutureDatedEntriesAreRejectedAfterClockRollback() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let future = ClipboardClip(text: "Future sample", copiedAt: now.addingTimeInterval(60))
        let recent = ClipboardClip(text: "Current sample", copiedAt: now)
        XCTAssertEqual(ClipboardHistory(clips: [future, recent], now: now).clips, [recent])

        var history = ClipboardHistory(clips: [future, recent], now: future.copiedAt)
        XCTAssertNil(history.availableClip(future.id, at: now))
        XCTAssertNil(history.exportSelection([future.id, recent.id], at: now))
        XCTAssertEqual(history.availableClip(recent.id, at: now), recent)
        XCTAssertEqual(history.exportSelection([recent.id], at: now), [recent])
        XCTAssertTrue(history.prune(at: now))
        XCTAssertEqual(history.clips, [recent])

        var recopy = ClipboardHistory(clips: [future, recent], now: future.copiedAt)
        XCTAssertTrue(recopy.record(future.text, at: now))
        let replacement = try XCTUnwrap(recopy.clips.first)
        XCTAssertNotEqual(replacement.id, future.id)
        XCTAssertEqual(replacement.copiedAt, now)
        XCTAssertNil(recopy.exportSelection([future.id], at: now))
        XCTAssertEqual(recopy.exportSelection([replacement.id], at: now), [replacement])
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
