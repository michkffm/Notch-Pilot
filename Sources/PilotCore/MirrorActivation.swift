import Foundation

/// A short-lived, in-memory lease that prevents a delayed permission result or
/// queued camera start from reviving the mirror after the viewer closes it.
public final class MirrorActivation: @unchecked Sendable {
    private let lock = NSLock()
    private var current: UUID?

    public init() {}

    public func begin() -> UUID {
        lock.withLock {
            let generation = UUID()
            current = generation
            return generation
        }
    }

    public func isCurrent(_ generation: UUID) -> Bool {
        lock.withLock { current == generation }
    }

    public func invalidate() {
        lock.withLock { current = nil }
    }
}
