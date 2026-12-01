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
        print("AppKit file drop payload passed: isolated pasteboard, link/copy, move rejection, URLs, duplicates")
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
