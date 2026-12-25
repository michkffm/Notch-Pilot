import Foundation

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

public enum TimingDisplay {
    public static func seconds(_ value: Duration) -> Double {
        let parts = value.components
        return max(0, Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
    }

    public static func clockText(_ value: Duration, roundUp: Bool = false) -> String {
        let parts = max(.zero, value).components
        let total = parts.seconds + (roundUp && parts.attoseconds > 0 ? 1 : 0)
        func pad(_ component: Int64) -> String {
            component < 10 ? "0\(component)" : String(component)
        }
        if total >= 3_600 {
            return "\(total / 3_600):\(pad(total / 60 % 60)):\(pad(total % 60))"
        }
        return "\(pad(total / 60)):\(pad(total % 60))"
    }

    public static func countdownFraction(remaining: Duration, total: Duration) -> Double {
        let divisor = seconds(total)
        guard divisor > 0 else { return 0 }
        return min(1, seconds(remaining) / divisor)
    }

    private static func fractionalTenth(_ elapsed: Duration) -> Int64 {
        max(.zero, elapsed).components.attoseconds / 100_000_000_000_000_000
    }

    public static func stopwatchText(_ elapsed: Duration) -> String {
        "\(clockText(elapsed)).\(fractionalTenth(elapsed))"
    }

    /// The same truncated precision as the visible stopwatch, expressed in total seconds.
    public static func lapSecondsText(_ elapsed: Duration, locale: Locale) -> String {
        let parts = max(.zero, elapsed).components
        return "\(parts.seconds)\(locale.decimalSeparator ?? ".")\(fractionalTenth(elapsed))"
    }

    public static func lapIntervals(_ splits: [Duration]) -> [Duration] {
        splits.enumerated().map { index, split in
            max(.zero, split - (index > 0 ? splits[index - 1] : .zero))
        }
    }

    public static func secondHand(_ elapsed: Duration) -> Double {
        seconds(elapsed).truncatingRemainder(dividingBy: 60) / 60
    }
}

/// CSV formats that work with a locale-independent import or German Excel.
public enum LapCSVFormat: Equatable, Sendable {
    case standard
    case germanExcel

    public func export(_ splits: [Duration]) -> String? {
        guard !splits.isEmpty else { return nil }
        let intervals = TimingDisplay.lapIntervals(splits)
        let fastest = intervals.indices.min { intervals[$0] < intervals[$1] }
        let semicolon = self == .germanExcel
        let delimiter = semicolon ? ";" : ","
        let numberLocale = Locale(identifier: "en_US_POSIX")

        func seconds(_ value: Duration) -> String {
            let text = String(format: "%.3f", locale: numberLocale, TimingDisplay.seconds(value))
            return semicolon ? text.replacingOccurrences(of: ".", with: ",") : text
        }

        let headers = semicolon
            ? ["Runde", "Rundenzeit_Sekunden", "Gesamtzeit_Sekunden", "Beste_Runde"]
            : ["lap", "lap_seconds", "total_seconds", "best_lap"]
        var csv = (semicolon ? "\u{FEFF}" : "") + headers.joined(separator: delimiter) + "\r\n"
        for index in intervals.indices {
            let row = [String(index + 1), seconds(intervals[index]), seconds(splits[index]),
                       index == fastest ? "1" : "0"]
            csv += row.joined(separator: delimiter) + "\r\n"
        }
        return csv
    }
}
