import Foundation

public struct AgendaTint: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init?(red: Double, green: Double, blue: Double) {
        guard [red, green, blue].allSatisfy(\.isFinite) else { return nil }
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }
}

public struct AgendaEvent: Equatable, Sendable {
    public let title: String
    public let start: Date
    public let end: Date
    public let allDay: Bool
    public let calendarName: String
    public let tint: AgendaTint?

    public init(title: String, start: Date, end: Date, allDay: Bool,
                calendarName: String = "", tint: AgendaTint? = nil) {
        self.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        self.start = start
        self.end = end
        self.allDay = allDay
        self.calendarName = String(calendarName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        self.tint = tint
    }
}

/// Timing for one visible calendar row, relative to its own civil day.
public struct AgendaRowTiming: Equatable, Sendable {
    public enum Start: Equatable, Sendable {
        case allDay, ongoing, continuation
        case at(Date)
    }

    public let start: Start
    public let endTime: Date?

    public init(event: AgendaEvent, day: Date, nextDay: Date, now: Date) {
        if event.allDay {
            start = .allDay
            endTime = nil
            return
        }
        if day <= now, now < nextDay, event.start <= now, now < event.end {
            start = .ongoing
        } else if event.start < day {
            start = .continuation
        } else {
            start = .at(event.start)
        }
        // Don't present the following day's midnight as this day's end time.
        endTime = event.end > max(event.start, day) && event.end < nextDay ? event.end : nil
    }
}

/// A short day list and the number of qualifying events beyond its cap.
public struct AgendaDayPreview: Equatable, Sendable {
    public let events: [AgendaEvent]
    public let remainingCount: Int

    fileprivate init(orderedEvents: [AgendaEvent]) {
        events = Array(orderedEvents.prefix(12))
        remainingCount = orderedEvents.count - events.count
    }
}

public struct AgendaWindow: Equatable, Sendable {
    public let now: Date
    public let today: Date
    public let tomorrow: Date
    public let end: Date

    public init?(now: Date, calendar: Calendar = .autoupdatingCurrent) {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: tomorrow) else { return nil }
        self.now = now
        self.today = today
        self.tomorrow = tomorrow
        self.end = end
    }

    /// Recompute civil boundaries, because the old day can still contain
    /// the current instant after the system time zone changes.
    public func matchesCurrentRange(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard let current = Self(now: date, calendar: calendar) else { return false }
        return today == current.today && tomorrow == current.tomorrow && end == current.end
    }

    /// A clock correction also invalidates row timing inside the same civil days.
    public func requiresReload(at date: Date, afterClockChange: Bool = false,
                               calendar: Calendar = .autoupdatingCurrent) -> Bool {
        afterClockChange || !matchesCurrentRange(at: date, calendar: calendar)
    }

    public enum RefreshAction: Equatable, Sendable {
        case unchanged, updateInPlace, replace
    }

    /// A same-day update can leave valid rows visible until their replacement arrives.
    public func refreshAction(at date: Date, force: Bool, updating: Bool,
                              calendar: Calendar = .autoupdatingCurrent) -> RefreshAction {
        guard matchesCurrentRange(at: date, calendar: calendar) else { return .replace }
        return force && !updating ? .updateInPlace : .unchanged
    }

    public func todayPreview(_ events: [AgendaEvent]) -> AgendaDayPreview {
        ordered(events.filter { event in
            overlaps(event, from: today, until: tomorrow) &&
                (event.allDay || (event.start == event.end ? event.end.addingTimeInterval(1) > now : event.end > now))
        })
    }

    public func tomorrowPreview(_ events: [AgendaEvent]) -> AgendaDayPreview {
        ordered(events.filter { overlaps($0, from: tomorrow, until: end) })
    }

    /// The next visible change in today's timed rows. Midnight is handled
    /// separately by the civil-day notification; all-day rows need no wake.
    public func nextVisibleChange(in preview: AgendaDayPreview) -> Date? {
        var next: Date?
        for event in preview.events where !event.allDay {
            // An instant keeps its time label; remove it just after it occurs.
            let boundary = if event.start == event.end {
                event.end.addingTimeInterval(1)
            } else if event.start > now {
                event.start
            } else {
                event.end
            }
            guard boundary > now, boundary < tomorrow else { continue }
            next = min(next ?? boundary, boundary)
        }
        return next
    }

    private func overlaps(_ event: AgendaEvent, from start: Date, until end: Date) -> Bool {
        guard event.end >= event.start, event.start < end else { return false }
        return event.start == event.end ? event.start >= start : event.end > start
    }

    private func ordered(_ events: [AgendaEvent]) -> AgendaDayPreview {
        AgendaDayPreview(orderedEvents: events.sorted {
            if $0.allDay != $1.allDay { return $0.allDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.title < $1.title
        })
    }
}

/// Merge database changes received during one agenda scan into a single follow-up.
public struct AgendaChangeBurst: Sendable {
    private var reading = false
    private var needsFollowUp = false

    public init() {}

    public mutating func beginRead() {
        reading = true
        needsFollowUp = false
    }

    /// The caller can start now if no read is underway.
    public mutating func requestRefresh() -> Bool {
        guard reading else { return true }
        needsFollowUp = true
        return false
    }

    /// Consume the pending change. A replacement-range scan also satisfies it.
    public mutating func finishRead() -> Bool {
        defer { self = Self() }
        return needsFollowUp
    }
}
