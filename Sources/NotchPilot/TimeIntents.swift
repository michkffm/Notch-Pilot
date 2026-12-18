#if os(macOS)
import AppIntents

struct StartPilotTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Timer starten"

    @Parameter(title: "Minuten") var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Notch-Pilot-Timer für \(\.$minutes) Minuten starten")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = PilotTimeModel.shared
        guard model.canStartNewTimer else {
            return .result(dialog: "Beenden Sie zuerst den laufenden oder pausierten Notch-Pilot-Timer.")
        }
        guard model.startTimer(minutes: minutes) else {
            return .result(dialog: "Bitte wählen Sie eine Dauer zwischen 1 und 1440 Minuten.")
        }
        if minutes == 1 { return .result(dialog: "Notch-Pilot-Timer für eine Minute gestartet.") }
        return .result(dialog: "Notch-Pilot-Timer für \(minutes) Minuten gestartet.")
    }
}

struct StartPilotFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Fokus 25/5 starten"
    static let description: IntentDescription? = IntentDescription("Vier Fokusblöcke mit je 25 Minuten und 5 Minuten Pause dazwischen.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.beginFocus() { return .result(dialog: "Fokus 25/5 gestartet.") }
        return .result(dialog: "Beenden Sie zuerst den laufenden oder pausierten Notch-Pilot-Timer.")
    }
}

struct CancelPilotTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Timer abbrechen"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.cancelTimer() { return .result(dialog: "Notch-Pilot-Timer abgebrochen.") }
        return .result(dialog: "Es läuft kein Notch-Pilot-Timer.")
    }
}

struct StartPilotStopwatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Stoppuhr starten"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.startStopwatch() { return .result(dialog: "Notch-Pilot-Stoppuhr läuft.") }
        return .result(dialog: "Die Notch-Pilot-Stoppuhr läuft bereits.")
    }
}

struct StopPilotStopwatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Stoppuhr stoppen"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.stopStopwatch() { return .result(dialog: "Notch-Pilot-Stoppuhr gestoppt.") }
        return .result(dialog: "Die Notch-Pilot-Stoppuhr ist bereits angehalten.")
    }
}

struct RecordPilotLapIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Runde speichern"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.recordLap() { return .result(dialog: "Runde gespeichert.") }
        return .result(dialog: "Starten Sie zuerst die Notch-Pilot-Stoppuhr.")
    }
}
struct PilotTimerRemainingIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Restzeit abfragen"

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let total = PilotTimeModel.shared.timerRemainingSeconds
        guard total > 0 else { return restTimeResult("Es läuft kein Notch-Pilot-Timer.") }
        let minutes = total / 60
        let seconds = total % 60
        if minutes == 0 {
            if seconds == 1 { return restTimeResult("Noch eine Sekunde.") }
            return restTimeResult("Noch \(seconds) Sekunden.")
        }
        if seconds == 0 {
            if minutes == 1 { return restTimeResult("Noch eine Minute.") }
            return restTimeResult("Noch \(minutes) Minuten.")
        }
        if minutes == 1 {
            if seconds == 1 { return restTimeResult("Noch eine Minute und eine Sekunde.") }
            return restTimeResult("Noch eine Minute und \(seconds) Sekunden.")
        }
        if seconds == 1 { return restTimeResult("Noch \(minutes) Minuten und eine Sekunde.") }
        return restTimeResult("Noch \(minutes) Minuten und \(seconds) Sekunden.")
    }

    private func restTimeResult(_ message: LocalizedStringResource) -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        .result(value: String(localized: message), dialog: IntentDialog(message))
    }
}
struct PausePilotTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Timer pausieren"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.pauseTimer() { return .result(dialog: "Notch-Pilot-Timer pausiert.") }
        return .result(dialog: "Es läuft kein Notch-Pilot-Timer.")
    }
}

struct ResumePilotTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Notch-Pilot-Timer fortsetzen"

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if PilotTimeModel.shared.resumeTimer() { return .result(dialog: "Notch-Pilot-Timer fortgesetzt.") }
        return .result(dialog: "Es ist kein Notch-Pilot-Timer pausiert.")
    }
}

struct PilotTimeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartPilotTimerIntent(),
            phrases: ["Timer mit \(.applicationName) starten"],
            shortTitle: "Timer starten",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StartPilotFocusIntent(),
            phrases: ["Fokus in \(.applicationName) starten"],
            shortTitle: "Fokus 25/5 starten",
            systemImageName: "scope"
        )
        AppShortcut(
            intent: PausePilotTimerIntent(),
            phrases: ["Timer in \(.applicationName) pausieren"],
            shortTitle: "Pause",
            systemImageName: "pause.fill"
        )
        AppShortcut(
            intent: ResumePilotTimerIntent(),
            phrases: ["Timer in \(.applicationName) fortsetzen"],
            shortTitle: "Fortsetzen",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: CancelPilotTimerIntent(),
            phrases: ["Timer in \(.applicationName) abbrechen"],
            shortTitle: "Abbrechen",
            systemImageName: "xmark.circle"
        )
        AppShortcut(
            intent: PilotTimerRemainingIntent(),
            phrases: ["Restzeit in \(.applicationName) abfragen"],
            shortTitle: "Restzeit",
            systemImageName: "hourglass"
        )
        AppShortcut(
            intent: StartPilotStopwatchIntent(),
            phrases: ["Stoppuhr in \(.applicationName) starten"],
            shortTitle: "Stoppuhr starten",
            systemImageName: "stopwatch"
        )
        AppShortcut(
            intent: StopPilotStopwatchIntent(),
            phrases: ["Stoppuhr in \(.applicationName) stoppen"],
            shortTitle: "Stoppuhr stoppen",
            systemImageName: "stop.fill"
        )
        AppShortcut(
            intent: RecordPilotLapIntent(),
            phrases: ["Runde in \(.applicationName) speichern"],
            shortTitle: "Runde speichern",
            systemImageName: "flag.fill"
        )
    }
}
#endif
