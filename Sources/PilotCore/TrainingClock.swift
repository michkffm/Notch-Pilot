public struct TrainingPlan: Equatable, Sendable {
    public enum PhaseKind: Equatable, Sendable { case preparation, work, rest }
    public struct Phase: Equatable, Sendable {
        public let kind: PhaseKind
        public let round: Int
        public let rounds: Int
        public let seconds: Int
    }

    public enum PhaseDirection: Sendable { case previous, next }

    public static func adjacentPhaseIndex(in phases: [Phase], from index: Int,
                                          direction: PhaseDirection) -> Int? {
        guard phases.indices.contains(index) else { return nil }
        let adjacent = index + (direction == .previous ? -1 : 1)
        return phases.indices.contains(adjacent) ? adjacent : nil
    }

    public struct Transition: Equatable, Sendable {
        public let index: Int
        public let startedAt: Duration
    }

    /// Skip expired phases on delayed wake without shifting the remaining schedule.
    public static func nextPhase(in phases: [Phase], after index: Int,
                                 deadline: Duration, at now: Duration) -> Transition? {
        guard phases.indices.contains(index), now >= deadline else { return nil }
        var start = deadline
        for next in phases.indices.dropFirst(index + 1) {
            let end = start + .seconds(phases[next].seconds)
            if end > now { return Transition(index: next, startedAt: start) }
            start = end
        }
        return nil
    }

    public let work: Int
    public let rest: Int
    public let rounds: Int
    public let preparation: Int

    public init?(work: Int, rest: Int, rounds: Int, preparation: Int = 0) {
        guard (1...3_600).contains(work), (0...3_600).contains(rest), (1...99).contains(rounds),
              (0...30).contains(preparation) else { return nil }
        self.work = work
        self.rest = rest
        self.rounds = rounds
        self.preparation = preparation
    }

    public static let focusPreset = TrainingPlan(work: 25 * 60, rest: 5 * 60, rounds: 4)

    public var phases: [Phase] {
        let ready = preparation > 0
            ? [Phase(kind: .preparation, round: 1, rounds: rounds, seconds: preparation)] : []
        return ready + (1...rounds).flatMap { round in
            let effort = Phase(kind: .work, round: round, rounds: rounds, seconds: work)
            guard rest > 0, round < rounds else { return [effort] }
            return [effort, Phase(kind: .rest, round: round, rounds: rounds, seconds: rest)]
        }
    }
}

public enum CountdownCue {
    public struct Mark: Equatable, Sendable {
        public let secondsRemaining: Int
        public let isFinalCountdown: Bool
    }

    /// The next strictly future boundary, optionally below an already consumed mark.
    public static func next(remaining: Duration, every: Int, final: Int, after previous: Mark? = nil) -> Mark? {
        let seconds = min(86_400, TimingDisplay.seconds(remaining))
        let maximum = min(Int(seconds.rounded(.up)) - 1, (previous?.secondsRemaining ?? 86_400) - 1)
        guard maximum > 0 else { return nil }
        let regular = every > 0 ? (maximum / every) * every : 0
        let finalMark = min(maximum, max(0, final))
        let selected = max(regular, finalMark)
        guard selected > 0 else { return nil }
        return Mark(secondsRemaining: selected, isFinalCountdown: finalMark == selected)
    }
}
