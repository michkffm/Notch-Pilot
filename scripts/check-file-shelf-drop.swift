import AppKit
import Foundation

// Runs on a hosted Mac with an isolated, in-memory pasteboard. This does not
// interact with the general clipboard, Finder, or an actual drag gesture.
@main
enum CheckFileShelfDrop {
    @MainActor
    static func main() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }

        let first = URL(fileURLWithPath: "/tmp/Notch Pilot fixture A.txt", isDirectory: false)
        let second = URL(fileURLWithPath: "/tmp/Notch Pilot fixture B.txt", isDirectory: false)
        let web = try requireURL("https://example.invalid")
        let samples: [NSPasteboardWriting] = [first as NSURL, web as NSURL, second as NSURL]
        try check(board.writeObjects(samples), "Could not write to the isolated pasteboard")

        try check(ShelfDropPayload.operation(enabled: true, pasteboard: board,
            available: [.copy, .link, .move]) == .link, "Link should take precedence")
        try check(ShelfDropPayload.operation(enabled: true, pasteboard: board,
            available: [.copy, .move]) == .copy, "Copy should be accepted when link is unavailable")
        try check(ShelfDropPayload.operation(enabled: true, pasteboard: board,
            available: .move).isEmpty, "A move-only drag should not be accepted")
        try check(ShelfDropPayload.operation(enabled: false, pasteboard: board,
            available: [.link, .copy]).isEmpty, "A disabled drop zone should reject the drag")

        let refs = ShelfDropPayload.fileURLs(in: board)
        try check(refs == [first, second], "Only the original file URLs should be read, in order")
        var shelf = FileShelf()
        try check(shelf.addBatch(refs) == .init(added: 2, skipped: 0), "The shelf should accept both references")
        try check(shelf.addBatch(refs) == .init(added: 0, skipped: 2), "A repeated payload should not duplicate references")
        try check(shelf.items == [first, second], "The retained paths should match the source references")

        board.clearContents()
        try check(board.writeObjects([web as NSURL, "plain text" as NSString]), "Could not write non-file fixtures")
        try check(ShelfDropPayload.operation(enabled: true, pasteboard: board,
            available: [.link, .copy]).isEmpty, "Non-file URLs and text should not be accepted")
        try check(ShelfDropPayload.fileURLs(in: board).isEmpty, "Non-file fixtures must not produce shelf references")
        board.clearContents()
        guard let outgoing = ShelfDragPayload.pasteboardItem(for: first, pressedURL: first) else {
            throw Failure(errorDescription: "Could not build a native drag item")
        }
        try check(outgoing.types == [.fileURL], "Outgoing drag must advertise only a native file URL")
        try check(board.writeObjects([outgoing]), "Could not write the outgoing fixture")
        try check(ShelfDropPayload.fileURLs(in: board) == [first], "Drag must point to the exact stored reference")
        try check(ShelfDragPayload.pasteboardItem(for: second, pressedURL: first) == nil,
            "An updated row must not drag a different file from the one pressed")
        try check(ShelfDragPayload.pasteboardItem(for: web, pressedURL: web) == nil, "A web URL must not be advertised")
        try check(ShelfDragPayload.operation(for: .outsideApplication) == .copy, "Outgoing drag must be copy only")
        try check(ShelfDragPayload.operation(for: .withinApplication).isEmpty, "Internal drag should not be accepted")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let original = scratch.appendingPathComponent("reference.txt")
        let moved = scratch.appendingPathComponent("moved.txt")
        try Data("fixture".utf8).write(to: original)
        try check(ShelfReferenceAvailability.canReveal(original), "A present file should be revealable")
        try FileManager.default.moveItem(at: original, to: moved)
        try check(!ShelfReferenceAvailability.canReveal(original), "A moved file should be reported unavailable")
        try check(!ShelfReferenceAvailability.canReveal(scratch), "A directory replacing a file is not a shelf file")
        try FileManager.default.moveItem(at: moved, to: original)
        try check(ShelfReferenceAvailability.canReveal(original), "A file returned to its original path should be revealable again")
        try check(!ShelfReferenceAvailability.canReveal(web), "Never inspect a non-file URL")
        print("Shelf reference availability passed: present, moved, directory, restored and non-file")
        print("AppKit shelf payload passed: isolated native drag, drop, reference round-trip and copy-only export")
    }

    private struct Failure: LocalizedError {
        var errorDescription: String?
    }

    private static func check(_ value: Bool, _ message: String) throws {
        guard value else { throw Failure(errorDescription: message) }
    }

    private static func requireURL(_ value: String) throws -> URL {
        guard let url = URL(string: value) else { throw Failure(errorDescription: "Invalid URL fixture") }
        return url
    }
}
