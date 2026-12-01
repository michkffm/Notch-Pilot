import Foundation
import XCTest
@testable import PilotCore

final class FileShelfTests: XCTestCase {
    func testOnlyLocalFileReferencesAndNoLexicalDuplicates() throws {
        var shelf = FileShelf()
        let file = URL(fileURLWithPath: "/tmp/Pilot Test.txt", isDirectory: false)
        XCTAssertTrue(shelf.add(file))
        XCTAssertFalse(shelf.add(try XCTUnwrap(URL(string: "file:///tmp/./Pilot%20Test.txt"))))
        for rejected in ["https://example.com/a", "file://remote.example/tmp/a",
                         "file:///tmp/folder/", "file:///tmp/a/../file", "file:///", "file:///tmp/file?q=1"] {
            XCTAssertFalse(shelf.add(try XCTUnwrap(URL(string: rejected))))
        }
        XCTAssertEqual(shelf.items, [file])
    }

    func testClearingARealTemporaryReferenceKeepsItsOriginalBytes() throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: directory) }
        let original = directory.appending(path: "Testdatei.txt", directoryHint: .notDirectory)
        let bytes = Data("Synthetic verification only.".utf8)
        try bytes.write(to: original)
        var shelf = FileShelf()
        XCTAssertFalse(shelf.add(directory))
        XCTAssertTrue(shelf.add(original))
        XCTAssertFalse(shelf.add(original))
        shelf.remove(original)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertTrue(shelf.add(original))
        shelf.clear()
        XCTAssertEqual(try Data(contentsOf: original), bytes)
        XCTAssertTrue(shelf.items.isEmpty)
    }

    func testSameNamedFilesNeedHintsOnlyWhileBothArePresent() {
        let first = URL(fileURLWithPath: "/tmp/Drafts/Report.pdf", isDirectory: false)
        let second = URL(fileURLWithPath: "/tmp/Archive/Report.pdf", isDirectory: false)
        let unrelated = URL(fileURLWithPath: "/tmp/Archive/Notes.txt", isDirectory: false)
        var shelf = FileShelf()
        XCTAssertTrue(shelf.add(first))
        XCTAssertTrue(shelf.add(unrelated))
        XCTAssertTrue(shelf.repeatedFileNames.isEmpty)
        XCTAssertTrue(shelf.add(second))
        XCTAssertEqual(shelf.items, [first, unrelated, second])
        XCTAssertEqual(shelf.repeatedFileNames, ["Report.pdf"])
        shelf.remove(first)
        XCTAssertTrue(shelf.repeatedFileNames.isEmpty)
    }

    func testBatchReportsDuplicateInvalidAndOverflowWithoutChangingOrder() {
        var shelf = FileShelf()
        let files = (0...FileShelf.capacity).map {
            URL(fileURLWithPath: "/tmp/batch-\($0).txt", isDirectory: false)
        }
        XCTAssertTrue(shelf.add(files[0]))
        let candidates = [files[0], URL(fileURLWithPath: "/tmp/folder", isDirectory: true)] + Array(files.dropFirst())
        let result = shelf.addBatch(candidates)
        XCTAssertEqual(result.added, 18)
        XCTAssertEqual(result.skipped, 4)
        XCTAssertEqual(shelf.items, Array(files.prefix(19)))

        let fill = shelf.addBatch(Array(files.suffix(2)))
        XCTAssertEqual(fill.added, 1)
        XCTAssertEqual(fill.skipped, 1)
        XCTAssertEqual(shelf.items, Array(files.prefix(20)))

        XCTAssertEqual(shelf.addBatch([files[20]]).skipped, 1)
        XCTAssertEqual(shelf.addBatch([]).skipped, 0)
    }

    func testCapacityRemovalAndClearAffectOnlyReferences() throws {
        var shelf = FileShelf()
        for index in 0..<FileShelf.capacity {
            XCTAssertTrue(shelf.add(URL(fileURLWithPath: "/tmp/fixture-\(index).txt", isDirectory: false)))
        }
        let extra = URL(fileURLWithPath: "/tmp/extra.txt", isDirectory: false)
        XCTAssertFalse(shelf.add(extra))
        shelf.remove(try XCTUnwrap(shelf.items.first))
        XCTAssertTrue(shelf.add(extra))
        shelf.clear()
        XCTAssertTrue(shelf.items.isEmpty)
    }
}
