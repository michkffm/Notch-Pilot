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
