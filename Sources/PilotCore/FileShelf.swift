import Foundation

/// An ephemeral, bounded list of path references. This type never accesses the file system.
public struct FileShelf: Sendable {
    public static let capacity = 20
    public private(set) var items: [URL] = []

    public init() {}

    @discardableResult
    public mutating func add(_ candidate: URL) -> Bool {
        let host = candidate.host?.lowercased() ?? ""
        guard items.count < Self.capacity, candidate.isFileURL,
              host.isEmpty || host == "localhost",
              candidate.user == nil, candidate.password == nil, candidate.port == nil,
              candidate.query == nil, candidate.fragment == nil,
              candidate.path.hasPrefix("/"), !candidate.hasDirectoryPath else { return false }
        // Reject traversal instead of resolving it: a ".." after a symlink
        // can have different meaning from a lexical rewrite. No filesystem I/O.
        let components = candidate.path.split(separator: "/")
        guard !components.isEmpty, !components.contains(".."), !candidate.path.utf8.contains(0) else { return false }
        let canonical = components.filter { $0 != "." }.joined(separator: "/")
        guard !canonical.isEmpty else { return false }
        let reference = URL(fileURLWithPath: "/" + canonical, isDirectory: false)
        guard !items.contains(reference) else { return false }
        items.append(reference)
        return true
    }

    public struct Intake: Equatable, Sendable {
        public let added: Int
        public let skipped: Int
    }

    /// Bound work per intake and report every reference that was not accepted.
    public mutating func addBatch(_ candidates: [URL]) -> Intake {
        let before = items.count
        for candidate in candidates.prefix(Self.capacity) {
            guard items.count < Self.capacity else { break }
            add(candidate)
        }
        let added = items.count - before
        return Intake(added: added, skipped: candidates.count - added)
    }

    /// Duplicate names need a path hint; never query Finder or directory metadata.
    public var repeatedFileNames: Set<String> {
        var seen = Set<String>()
        var repeated = Set<String>()
        for item in items {
            let name = item.lastPathComponent
            if !seen.insert(name).inserted { repeated.insert(name) }
        }
        return repeated
    }

    public mutating func remove(_ reference: URL) {
        items.removeAll { $0 == reference }
    }

    public mutating func clear() {
        items.removeAll()
    }
}
