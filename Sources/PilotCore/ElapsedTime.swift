/// Elapsed time derived from a monotonic clock supplied by the caller.
public struct Stopwatch {
    private var anchor: Duration?
    private var accumulated: Duration = .zero
    public private(set) var laps: [Duration] = []
    public var running: Bool { anchor != nil }
    public init() {}
    public mutating func start(at now: Duration) { if anchor == nil { anchor = now } }
    public mutating func stop(at now: Duration) {
        accumulated = elapsed(at: now)
        anchor = nil
    }
    public func elapsed(at now: Duration) -> Duration {
        guard let anchor else { return accumulated }
        return accumulated + max(.zero, now - anchor)
    }
    public mutating func recordLap(at now: Duration) {
        guard running else { return }
        laps.append(elapsed(at: now))
    }
    public mutating func reset() { self = Self() }
}

public struct Countdown {
    public private(set) var deadline: Duration?
    public init() {}
    public mutating func start(for interval: Duration, at now: Duration) {
        deadline = interval > .zero ? now + interval : nil
    }
    public func remaining(at now: Duration) -> Duration {
        deadline.map { max(.zero, $0 - now) } ?? .zero
    }
    public mutating func cancel() { deadline = nil }
}
