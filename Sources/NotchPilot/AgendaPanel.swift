#if os(macOS)
import Combine
import CoreGraphics
import EventKit
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
struct AgendaPanel: View {
    @Environment(\.locale) private var locale
    @State private var state = Status.loading
    @State private var refresh = 0
    @State private var updatingPreview = false
    @State private var requesting = false
    @State private var reader: VisibleAgendaReader?
    @State private var changeBurst = AgendaChangeBurst()
    let close: () -> Void

    private enum Status {
        case loading, needsPermission, unavailable, failed
        case loaded(today: AgendaDayPreview, tomorrow: AgendaDayPreview, window: AgendaWindow)
    }

    var body: some View {
        let observedReader = reader
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Kalender", systemImage: "calendar")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Schließen", action: close)
            }
            if let moonWindow {
                HStack(alignment: .top, spacing: 8) {
                    moonBadge("Heute", date: moonWindow.today)
                    moonBadge("Morgen", date: moonWindow.tomorrow)
                }
            }
            OptInAgendaWeather()
            switch state {
            case .loading:
                ProgressView("Termine werden geladen …")
            case .needsPermission:
                Text("Notch-Pilot liest nur Termine für heute und morgen. Es wird nichts geändert, gespeichert oder übertragen.")
                    .foregroundStyle(.secondary)
                Button("Kalenderzugriff erlauben") { Task { await requestPermission() } }
                    .disabled(requesting)
            case .unavailable:
                Text("Kalenderzugriff ist nicht erlaubt. Sie können ihn in den Systemeinstellungen unter Datenschutz & Sicherheit → Kalender freigeben.")
                    .foregroundStyle(.secondary)
                Button("Erneut prüfen") { refresh &+= 1 }
            case .failed:
                Text("Kalender konnte nicht geladen werden.").foregroundStyle(.secondary)
                Button("Erneut prüfen") { refresh &+= 1 }
            case .loaded(let today, let tomorrow, let window):
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        day("Heute", date: window.today, items: today, until: window.tomorrow, now: window.now,
                            icon: "sun.max", accent: .orange)
                        day("Morgen", date: window.tomorrow, items: tomorrow, until: window.end, now: window.now,
                            icon: "sun.horizon", accent: .blue)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 254)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: refresh) { await load() }
        .task(id: nextVisibleChange) {
            guard let deadline = nextVisibleChange else { return }
            try? await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
            guard !Task.isCancelled, nextVisibleChange == deadline else { return }
            refreshVisiblePreview(force: true)
        }
        .onReceive(agendaTimeChanges) { change in
            refreshVisiblePreview(force: change.name == .NSSystemClockDidChange)
        }
        .task(id: observedReader?.id) {
            guard let observed = observedReader else { return }
            for await _ in observed.changes {
                guard !Task.isCancelled, reader?.id == observed.id else { return }
                if changeBurst.requestRefresh() { refreshVisiblePreview(force: true) }
            }
        }
        .onDisappear {
            releaseReader()
            state = .loading
        }
    }

    private var agendaTimeChanges: some Publisher<Notification, Never> {
        let center = NotificationCenter.default
        return center.publisher(for: .NSCalendarDayChanged)
            .merge(with: center.publisher(for: .NSSystemTimeZoneDidChange),
                   center.publisher(for: .NSSystemClockDidChange))
            .receive(on: DispatchQueue.main)
    }

    private var nextVisibleChange: Date? {
        guard !updatingPreview, case .loaded(let today, _, let window) = state else { return nil }
        return window.nextVisibleChange(in: today)
    }

    private var moonWindow: AgendaWindow? {
        if case .loaded(_, _, let window) = state { return window }
        return AgendaWindow(now: Date())
    }

    private func moonBadge(_ day: LocalizedStringKey, date: Date) -> some View {
        let phase = AgendaMoon.phase(on: date)
        let estimated = !AgendaMoon.hasEphemeris(on: date)
        return VStack(alignment: .leading, spacing: 3) {
            Text(day).font(.caption.weight(.semibold))
            Label(phase.title, systemImage: phase.symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if estimated {
                Text("Ungefähre Mondphase").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private func day(_ title: LocalizedStringKey, date: Date, items: AgendaDayPreview,
                     until nextDay: Date, now: Date, icon: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: icon).foregroundStyle(accent).accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(accent.opacity(0.12))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if items.events.isEmpty {
                Text("Keine Termine")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(10)
            }
            ForEach(Array(items.events.enumerated()), id: \.offset) { index, event in
                if index > 0 { Divider().padding(.horizontal, 10) }
                eventRow(event, timing: AgendaRowTiming(event: event, day: date, nextDay: nextDay, now: now))
            }
            if items.remainingCount > 0 {
                Divider().padding(.horizontal, 10)
                Text("Weitere Termine: \(items.remainingCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func eventRow(_ event: AgendaEvent, timing: AgendaRowTiming) -> some View {
        let marker = event.tint.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? .secondary
        return HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(marker)
                .frame(width: 3, height: 22)
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(.primary.opacity(0.22)) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    switch timing.start {
                    case .allDay: Text("Ganztägig")
                    case .ongoing: Text("Läuft")
                    case .continuation: Text("Fortsetzung")
                    case .at(let start): clockTime(start)
                    }
                }
                .font(.caption.weight(.semibold).monospacedDigit())
                if let end = timing.endTime {
                    HStack(spacing: 3) {
                        Text("Bis")
                        clockTime(end)
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 64, alignment: .leading)
            .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if event.title.isEmpty { Text("Termin ohne Titel") }
                    else { Text(verbatim: event.title) }
                }
                .lineLimit(2)
                .font(.callout.weight(.medium))
                if !event.calendarName.isEmpty {
                    Text(verbatim: event.calendarName)
                        .lineLimit(1)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private func clockTime(_ date: Date) -> Text {
        Text(date, format: .dateTime.hour().minute().locale(locale))
    }

    private func requestPermission() async {
        guard !requesting, EKEventStore.authorizationStatus(for: .event) == .notDetermined else { return }
        requesting = true
        defer { requesting = false }
        let store = EKEventStore()
        do {
            _ = try await withCheckedThrowingContinuation { (result: CheckedContinuation<Bool, any Error>) in
                store.requestFullAccessToEvents { granted, error in
                    if let error { result.resume(throwing: error) }
                    else { result.resume(returning: granted) }
                }
            }
            refresh &+= 1
        } catch {
            state = .failed
        }
    }

    private func releaseReader() {
        reader = nil
        changeBurst = AgendaChangeBurst()
        updatingPreview = false
    }

    private func refreshVisiblePreview(force: Bool) {
        guard case .loaded(_, _, let window) = state else { return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            releaseReader()
            state = .unavailable
            return
        }
        switch window.refreshAction(at: Date(), force: force, updating: updatingPreview) {
        case .unchanged: break
        case .updateInPlace:
            updatingPreview = true
            refresh &+= 1
        case .replace:
            state = .loading
            // An in-flight fetch will revalidate its date range before publishing.
            if !updatingPreview { refresh &+= 1 }
        }
    }

    private func load() async {
        guard !Task.isCancelled else { return }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: releaseReader(); state = .needsPermission; return
        case .fullAccess: break
        default: releaseReader(); state = .unavailable; return
        }
        guard let window = AgendaWindow(now: Date()) else {
            updatingPreview = false
            state = .failed
            return
        }
        if !updatingPreview { state = .loading }
        let active = reader ?? VisibleAgendaReader()
        if reader == nil { reader = active }
        changeBurst.beginRead()
        let result = await active.preview(window)
        guard !Task.isCancelled, reader?.id == active.id else { return }
        let needsFollowUp = changeBurst.finishRead()
        updatingPreview = false
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            releaseReader()
            state = .unavailable
            return
        }
        // The fetch used the initial range; never publish events for a different range.
        let current = Date()
        guard window.matchesCurrentRange(at: current), result.2.matchesCurrentRange(at: current) else {
            state = .loading
            refresh &+= 1
            return
        }
        state = .loaded(today: result.0, tomorrow: result.1, window: result.2)
        if needsFollowUp { refreshVisiblePreview(force: true) }
    }
}

// One store for the visible session; only bounded display values leave its actor.
private actor VisibleAgendaReader {
    nonisolated let id = UUID()
    nonisolated let changes: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation
    private var store: EKEventStore?
    private var observation: AgendaStoreObservation?

    init() {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.changes = stream
        self.continuation = continuation
    }

    func preview(_ window: AgendaWindow) -> (AgendaDayPreview, AgendaDayPreview, AgendaWindow) {
        let store = self.store ?? EKEventStore()
        if self.store == nil {
            self.store = store
            observation = AgendaStoreObservation(store: store, continuation: continuation)
        }
        let predicate = store.predicateForEvents(withStart: window.today, end: window.end, calendars: nil)
        let rgb = CGColorSpace(name: CGColorSpace.sRGB)
        let events = store.events(matching: predicate).compactMap { record -> AgendaEvent? in
            guard let start = record.startDate, let end = record.endDate else { return nil }
            let calendar = record.calendar
            let components = rgb.flatMap {
                calendar?.cgColor?.converted(to: $0, intent: .defaultIntent, options: nil)?.components
            }
            let tint = components.flatMap { values in
                guard values.count >= 3 else { return nil as AgendaTint? }
                return AgendaTint(red: Double(values[0]), green: Double(values[1]), blue: Double(values[2]))
            }
            return AgendaEvent(title: record.title ?? "", start: start, end: end, allDay: record.isAllDay,
                               calendarName: calendar?.title ?? "", tint: tint)
        }
        let current = AgendaWindow(now: Date()) ?? window
        return (current.todayPreview(events), current.tomorrowPreview(events), current)
    }
}

// Unregister even if the view is dismissed during a read.
private final class AgendaStoreObservation {
    private let token: NSObjectProtocol
    private let continuation: AsyncStream<Void>.Continuation

    init(store: EKEventStore, continuation: AsyncStream<Void>.Continuation) {
        self.continuation = continuation
        token = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: nil) { _ in
            continuation.yield(())
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
        continuation.finish()
    }
}

@MainActor
private struct OptInAgendaWeather: View {
    @Environment(\.locale) private var locale
    @State private var enabled = false
    @State private var retry = 0
    @State private var loading = true
    @State private var snapshot: AgendaWeatherSnapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Wetter für Frankfurt Flughafen", isOn: $enabled)
            Text("Beim Abruf erhält der Deutsche Wetterdienst Ihre IP-Adresse. Es wird kein GPS-Standort gesendet.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if enabled {
                Group {
                    if let snapshot, snapshot.expires > Date() {
                        let now = Date()
                        HStack(alignment: .top, spacing: 8) {
                            weatherRange("Rest des Tages", offset: 0, weather: snapshot.forecast, now: now)
                            weatherRange("Morgen", offset: 1, weather: snapshot.forecast, now: now)
                        }
                    } else if loading {
                        ProgressView("Wetter wird geladen …").font(.caption)
                    } else {
                        Text("Wetter gerade nicht verfügbar.").font(.caption)
                        Button("Erneut prüfen") { retry &+= 1 }
                    }
                    Link("Datenbasis: Deutscher Wetterdienst (DWD) · CC BY 4.0 · Stundenwerte zu Temperaturspannen zusammengefasst",
                         destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                        .font(.caption2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .task(id: retry) { await load() }
            }
        }
        .onChange(of: enabled) { _, isEnabled in
            if !isEnabled { snapshot = nil; loading = true }
        }
    }

    private func load() async {
        loading = true
        snapshot = nil
        let result = await FrankfurtWeather.store.visibleForecast()
        guard !Task.isCancelled else { return }
        snapshot = result
        loading = false
        if let result {
            // Clear expired data without refreshing or polling.
            try? await Task.sleep(for: .seconds(max(0, result.expires.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            snapshot = nil
        }
    }

    private func weatherRange(_ title: LocalizedStringKey, offset: Int,
                              weather: DWDStationForecast, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold))
            if let range = weather.localDay(offset: offset, now: now, remainingOnly: offset == 0)?.range {
                let low = range.lowerBound.formatted(.number.precision(.fractionLength(1)).locale(locale))
                let high = range.upperBound.formatted(.number.precision(.fractionLength(1)).locale(locale))
                Label {
                    Text(verbatim: low + "–" + high + " °C")
                        .font(.caption.monospacedDigit())
                } icon: { Image(systemName: "thermometer").accessibilityHidden(true) }
            } else {
                Text("Keine vollständige Vorhersage.").font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}

private extension AgendaMoon {
    var title: LocalizedStringKey {
        switch self {
        case .newMoon: "Neumond"
        case .waxingCrescent: "Zunehmende Sichel"
        case .firstQuarter: "Zunehmender Halbmond"
        case .waxingGibbous: "Zunehmender Mond"
        case .fullMoon: "Vollmond"
        case .waningGibbous: "Abnehmender Mond"
        case .lastQuarter: "Abnehmender Halbmond"
        case .waningCrescent: "Abnehmende Sichel"
        }
    }

    var symbol: String {
        switch self {
        case .newMoon: "moonphase.new.moon"
        case .waxingCrescent: "moonphase.waxing.crescent"
        case .firstQuarter: "moonphase.first.quarter"
        case .waxingGibbous: "moonphase.waxing.gibbous"
        case .fullMoon: "moonphase.full.moon"
        case .waningGibbous: "moonphase.waning.gibbous"
        case .lastQuarter: "moonphase.last.quarter"
        case .waningCrescent: "moonphase.waning.crescent"
        }
    }
}
#endif
