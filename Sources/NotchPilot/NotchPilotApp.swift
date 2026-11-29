import Foundation
#if SWIFT_PACKAGE
import PilotCore
#endif
#if os(macOS)
import AppKit
import SwiftUI

@main struct NotchPilotApp: App {
    @AppStorage("pilotLanguage") private var language = "de"
    var body: some Scene {
        let time = PilotTimeModel.shared
        MenuBarExtra {
            PilotPanel(time: time)
                .environment(\.locale, Locale(identifier: language))
        } label: {
            TimerMenuLabel(time: time)
                .environment(\.locale, Locale(identifier: language))
        }
        .menuBarExtraStyle(.window)
    }
}

private struct TimerMenuLabel: View {
    let time: PilotTimeModel

    var body: some View {
        if time.timerDeadline != nil {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Label(TimingDisplay.clockText(time.timerRemaining, roundUp: true), systemImage: "timer")
                    .monospacedDigit()
                    .accessibilityLabel("Notch-Pilot: Timer läuft")
                    .accessibilityValue(TimingDisplay.clockText(time.timerRemaining, roundUp: true))
            }
        } else if time.timerPaused {
            Label(TimingDisplay.clockText(time.timerRemaining, roundUp: true), systemImage: "pause.circle")
                .monospacedDigit()
                .accessibilityLabel("Notch-Pilot: Timer pausiert")
                .accessibilityValue(TimingDisplay.clockText(time.timerRemaining, roundUp: true))
        } else if time.timerFinished {
            Image(systemName: "checkmark.circle")
                .accessibilityLabel("Notch-Pilot: Timer abgelaufen")
        } else {
            Image(systemName: "timer")
                .accessibilityLabel("Notch-Pilot")
        }
    }
}

struct PilotPanel: View {
    private enum Page: String, CaseIterable { case timer, stopwatch, clipboard, hiit, tabata }
    @AppStorage("pilotPalette") private var paletteData = Data()
    @AppStorage("blinkTimer") private var blinkTimer = false
    @AppStorage("blinkBattery") private var blinkBattery = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editingAppearance = false
    @State private var editingAudio = false
    @AppStorage("blinkDialSecond") private var blinkDialSecond = true
    private var animateTicks: Bool { blinkDialSecond && !reduceMotion }
    @State private var lastExport: Bool?
    @State private var pulse = 0
    @State private var glow = false
    @State private var lastPulse: ContinuousClock.Instant?
    @State private var powerPulse = false
    private var palette: PilotPalette { PilotPalette(data: paletteData) }
    private var timerAccent: Color { palette.color(.header) }
    private var stopwatchAccent: Color { palette.color(.stopwatchAccent) }

    private var batteryState: BatteryPowerMode? { battery?.mode }

    @AppStorage("pilotLanguage") private var language = "de"
    @Environment(\.locale) private var locale
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("lastTimerSeconds") private var lastTimerSeconds = 300
    @State private var page = Page.timer
    @State private var battery: BatterySnapshot?
    @State private var customTime = false
    @State private var minutes = ""
    @State private var seconds = ""
    let time: PilotTimeModel

    private var scheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }

    private var timerActive: Bool { time.timerDeadline != nil || time.timerPaused }
    private var customDuration: Int? {
        guard let m = Int(minutes.isEmpty ? "0" : minutes), (0...1_440).contains(m),
              let s = Int(seconds.isEmpty ? "0" : seconds), (0...59).contains(s),
              TimeControls.allowedSeconds.contains(m * 60 + s) else { return nil }
        return m * 60 + s
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if editingAppearance {
                AppearancePanel(data: $paletteData) { editingAppearance = false }
            } else if editingAudio {
                AudioSettingsPanel(time: time) { editingAudio = false }
            } else {
                dashboard
            }
        }
        .padding(14)
        .frame(width: 364)
        .environment(\.pilotPalette, palette)
        .preferredColorScheme(scheme)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(palette.color(powerPulse ? .batteryCharging : .timerRing).opacity(glow ? 0.72 : 0),
                              lineWidth: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onChange(of: time.timerFinished) { _, finished in
            if finished && blinkTimer { startPulse(isPower: false) }
        }
        .onChange(of: batteryState) { before, after in
            if before != nil && after != nil && blinkBattery { startPulse(isPower: true) }
        }
        .task(id: pulse) { await pulseAttention() }
        .task {
            battery = BatterySnapshot.read()
            for await _ in BatterySnapshot.changes() {
                battery = BatterySnapshot.read()
            }
        }
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 12) {
            BatteryCard(snapshot: battery)
            MusicControls()
            switch page {
            case .timer: timerCard
            case .stopwatch: stopwatchCard
            case .clipboard: ClipboardPanel()
            case .hiit: TrainingPanel(time: time, tabata: false, animateTicks: animateTicks)
            case .tabata: TrainingPanel(time: time, tabata: true, animateTicks: animateTicks)
            }
        }
    }

    private func startPulse(isPower: Bool) {
        let now = ContinuousClock.now
        if let lastPulse, lastPulse.duration(to: now) < .seconds(3) { return }
        lastPulse = now
        powerPulse = isPower
        pulse &+= 1
    }

    private func pulseAttention() async {
        guard pulse > 0 else { return }
        defer { glow = false }
        let clock = ContinuousClock()
        do {
            if reduceMotion {
                glow = true
                try await clock.sleep(for: .seconds(2))
            } else {
                for _ in 0..<2 {
                    withAnimation(.easeInOut(duration: 0.3)) { glow = true }
                    try await clock.sleep(for: .milliseconds(550))
                    withAnimation(.easeInOut(duration: 0.3)) { glow = false }
                    try await clock.sleep(for: .milliseconds(550))
                }
            }
        } catch {
            // Closing the panel or superseding the hint cancels its animation.
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Picker("Zeitwerkzeug", selection: $page) {
                Text("Timer").tag(Page.timer)
                Text("Stoppuhr").tag(Page.stopwatch)
                Text("Verlauf").tag(Page.clipboard)
                Text("HIIT").tag(Page.hiit)
                Text("Tabata").tag(Page.tabata)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .onChange(of: page) { _, _ in
                editingAppearance = false
                editingAudio = false
            }
            Menu {
                Picker("Sprache", selection: $language) {
                    Text(verbatim: "Deutsch").tag("de")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Français").tag("fr")
                    Text(verbatim: "Español").tag("es")
                }
                Picker("Design", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Hell").tag("light")
                    Text("Dunkel").tag("dark")
                }
                Button("Farben & Hinweise") { editingAudio = false; editingAppearance = true }
                Button("Töne & Ansagen") { editingAppearance = false; editingAudio = true }
                Divider()
                Button("Notch-Pilot beenden") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
            }
            .fixedSize()
            .accessibilityLabel("Einstellungen")
        }
    }

    private var timerCard: some View {
        VStack(spacing: 11) {
            if time.timerDeadline != nil {
                TimelineView(.periodic(from: .now, by: animateTicks ? 0.5 : 1)) { context in
                    timerDial(time.timerRemaining, total: time.timerTotal, status: "Restzeit",
                              activeTickOpacity: tickOpacity(at: context.date, enabled: animateTicks))
                }
            } else if time.timerPaused {
                timerDial(time.timerRemaining, total: time.timerTotal, status: "Pausiert")
            } else if time.timerFinished {
                timerDial(.zero, total: time.timerTotal, status: "Zeit abgelaufen")
            } else {
                let saved = Duration.seconds(lastTimerSeconds)
                timerDial(saved, total: saved, status: "Bereit")
            }

            if timerActive {
                HStack(spacing: 8) {
                    Button { time.cancelTimer() } label: {
                        Text("Abbrechen").frame(maxWidth: .infinity)
                    }
                    Button {
                        if time.timerPaused { time.resumeTimer() } else { time.pauseTimer() }
                    } label: {
                        Label(time.timerPaused ? "Fortsetzen" : "Pause",
                              systemImage: time.timerPaused ? "play.fill" : "pause.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(timerAccent)
                }
            } else {
                HStack(spacing: 6) {
                    ForEach([1, 5, 15, 25], id: \.self) { preset in
                        Button("\(preset) min") { startTimer(preset * 60) }
                            .frame(maxWidth: .infinity)
                            .help("Schnellstart")
                    }
                    Button {
                        customTime.toggle()
                        if customTime {
                            minutes = String(lastTimerSeconds / 60)
                            seconds = String(lastTimerSeconds % 60)
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Eigene Dauer")
                    .help("Eigene Dauer einstellen")
                }

                if customTime {
                    HStack(spacing: 8) {
                        TextField("Minuten", text: $minutes).frame(width: 62)
                        TextField("Sekunden", text: $seconds).frame(width: 72)
                        Spacer()
                        Button("Start") {
                            if let customDuration { startTimer(customDuration) }
                        }
                        .disabled(customDuration == nil)
                        .buttonStyle(.borderedProminent)
                        .tint(timerAccent)
                    }
                    .textFieldStyle(.roundedBorder)
                } else {
                    Button {
                        startTimer(lastTimerSeconds)
                    } label: {
                        Label(time.timerFinished ? "Erneut starten" : "Timer starten", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(timerAccent)
                }
            }
        }
        .padding(12)
        .pilotCard()
    }

    private func timerDial(_ remaining: Duration, total: Duration, status: LocalizedStringKey,
                           activeTickOpacity: Double = 1) -> some View {
        PilotDial(
            value: TimingDisplay.clockText(remaining, roundUp: true),
            status: status,
            fraction: total > .zero ? 1 - TimingDisplay.countdownFraction(remaining: remaining, total: total) : 0,
            accent: timerAccent,
            showsHand: false,
            activeTickOpacity: activeTickOpacity
        )
    }

    private func startTimer(_ seconds: Int) {
        guard time.startTimer(seconds: seconds) else { return }
        lastTimerSeconds = seconds
        customTime = false
    }

    private var stopwatchCard: some View {
        VStack(spacing: 11) {
            if time.stopwatchRunning {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    stopwatchDial(time.stopwatchElapsed, status: "Läuft",
                                  activeTickOpacity: tickOpacity(at: context.date, enabled: animateTicks))
                }
            } else {
                let elapsed = time.stopwatchElapsed
                stopwatchDial(elapsed, status: elapsed > .zero ? "Angehalten" : "Bereit")
            }

            HStack(spacing: 7) {
                Button {
                    if time.stopwatchRunning { time.stopStopwatch() } else { time.startStopwatch() }
                } label: {
                    Label(time.stopwatchRunning ? "Stopp" : time.stopwatchElapsed > .zero ? "Fortsetzen" : "Start",
                          systemImage: time.stopwatchRunning ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(stopwatchAccent)

                Button("Runde") { time.recordLap() }
                    .disabled(!time.stopwatchRunning)
                Button("Zurücksetzen") { time.resetStopwatch() }
                    .disabled(time.stopwatchRunning || time.stopwatchElapsed == .zero)
                    .accessibilityLabel("Stoppuhr zurücksetzen")
            }

            LapBoard(splits: time.lapTimes)
            if !time.lapTimes.isEmpty {
                HStack {
                    if let lastExport {
                        Text(lastExport ? "CSV gespeichert" : "CSV konnte nicht gespeichert werden")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("CSV exportieren …") { LapExport.save(time.lapTimes) { lastExport = $0 } }
                        .help("Beim Speichern können Sie einen OneDrive-Ordner wählen.")
                }
            }

        }
        .padding(12)
        .pilotCard()
    }

    private func stopwatchDial(_ elapsed: Duration, status: LocalizedStringKey,
                               activeTickOpacity: Double = 1) -> some View {
        PilotDial(
            value: TimingDisplay.stopwatchText(elapsed)
                .replacingOccurrences(of: ".", with: locale.decimalSeparator ?? "."),
            status: status,
            fraction: TimingDisplay.secondHand(elapsed),
            accent: stopwatchAccent,
            showsHand: true,
            activeTickOpacity: activeTickOpacity
        )
    }
}

private func tickOpacity(at date: Date, enabled: Bool) -> Double {
    guard enabled else { return 1 }
    return Int((date.timeIntervalSinceReferenceDate * 2).rounded(.down)).isMultiple(of: 2) ? 0.28 : 1
}

private struct TrainingPanel: View {
    let time: PilotTimeModel
    let tabata: Bool
    let animateTicks: Bool
    @Environment(\.pilotPalette) private var palette
    @AppStorage private var work: Int
    @AppStorage private var rest: Int
    @AppStorage private var rounds: Int
    @AppStorage private var preparation: Int

    init(time: PilotTimeModel, tabata: Bool, animateTicks: Bool) {
        self.time = time
        self.tabata = tabata
        self.animateTicks = animateTicks
        let key = tabata ? "tabata" : "hiit"
        _work = AppStorage(wrappedValue: tabata ? 20 : 30, "training.\(key).work")
        _rest = AppStorage(wrappedValue: tabata ? 10 : 15, "training.\(key).rest")
        _rounds = AppStorage(wrappedValue: tabata ? 8 : 10, "training.\(key).rounds")
        _preparation = AppStorage(wrappedValue: 3, "training.\(key).preparation")
    }

    private var plan: TrainingPlan? { TrainingPlan(work: work, rest: rest, rounds: rounds, preparation: preparation) }

    var body: some View {
        VStack(spacing: 9) {
            if let phase = time.trainingPhase {
                HStack {
                    Label(phaseText(phase.kind), systemImage: phase.kind == .work ? "flame" : "clock")
                        .font(.headline)
                    Text(time.trainingIsTabata ? "Tabata" : "HIIT")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text("Runde \(phase.round) von \(phase.rounds)").font(.subheadline.monospacedDigit())
                if time.timerPaused {
                    dial(status: "Pausiert", opacity: 1)
                } else {
                    TimelineView(.periodic(from: .now, by: animateTicks ? 0.5 : 1)) { ctx in
                        dial(status: "Restzeit", opacity: tickOpacity(at: ctx.date, enabled: animateTicks))
                    }
                }
                if let next = time.nextTrainingPhase {
                    HStack {
                        Text("Danach")
                        Text(phaseText(next.kind)).fontWeight(.semibold)
                        Text("· \(next.seconds) Sek.")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Letzte Phase").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Abbrechen") { time.cancelTimer() }
                    Button(time.timerPaused ? "Fortsetzen" : "Pause") {
                        if time.timerPaused { time.resumeTimer() } else { time.pauseTimer() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.color(.header))
                }
            } else {
                if time.trainingFinished {
                    Label("Training beendet", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(tabata ? "Tabata" : "HIIT").font(.headline)
                    Spacer()
                    Button("Vorlage laden") { applyDefault() }
                }
                HStack {
                    durationField("Belastung", value: $work)
                    durationField("Pause", value: $rest)
                    durationField("Runden", value: $rounds)
                }
                HStack {
                    Text("Vorbereitung")
                    Picker("Vorbereitung", selection: $preparation) {
                        Text("Aus").tag(0)
                        Text("3 Sek.").tag(3)
                        Text("5 Sek.").tag(5)
                        Text("10 Sek.").tag(10)
                    }.labelsHidden()
                }
                Button {
                    if let plan { _ = time.beginTraining(plan, tabata: tabata) }
                } label: {
                    Label("Training starten", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .disabled(plan == nil || time.timerDeadline != nil || time.timerPaused)
                .buttonStyle(.borderedProminent)
                .tint(palette.color(.header))
            }
        }
        .padding(12)
        .pilotCard()
    }

    private func durationField(_ title: LocalizedStringKey, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number).textFieldStyle(.roundedBorder)
        }.frame(maxWidth: .infinity)
    }

    private func phaseText(_ kind: TrainingPlan.PhaseKind) -> LocalizedStringKey {
        switch kind {
        case .preparation: "Vorbereitung"
        case .work: "Belastung"
        case .rest: "Pause"
        }
    }

    private func dial(status: LocalizedStringKey, opacity: Double) -> some View {
        let remaining = time.timerRemaining
        return PilotDial(value: TimingDisplay.clockText(remaining, roundUp: true), status: status,
                         fraction: 1 - TimingDisplay.countdownFraction(remaining: remaining, total: time.timerTotal),
                         accent: palette.color(.header), showsHand: false, activeTickOpacity: opacity)
    }

    private func applyDefault() {
        work = tabata ? 20 : 30
        rest = tabata ? 10 : 15
        rounds = tabata ? 8 : 10
    }
}

private struct LapBoard: View {
    @Environment(\.locale) private var locale
    @Environment(\.pilotPalette) private var palette
    let splits: [Duration]

    var body: some View {
        let laps = TimingDisplay.lapIntervals(splits)
        let longest = laps.max() ?? .zero
        let fastest = laps.indices.min { laps[$0] < laps[$1] }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.color(.stopwatchAccent))
                    .accessibilityHidden(true)
                Text("Runden").font(.subheadline.weight(.semibold))
                Spacer()
                Text(laps.count, format: .number)
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .background(palette.color(.stopwatchAccent).opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Anzahl Runden")
            }
            if !laps.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(laps.indices.reversed(), id: \.self) { index in
                            let isFastest = laps.count > 1 && index == fastest
                            let color = palette.lap(index + 1)
                            VStack(spacing: 4) {
                                HStack {
                                    Text("Runde \(index + 1)")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(color.opacity(0.20), in: Capsule())
                                        .overlay { Capsule().strokeBorder(color.opacity(0.65), lineWidth: 1) }
                                    if isFastest {
                                        Label("Beste", systemImage: "star.fill")
                                            .font(.caption2).foregroundStyle(palette.color(.lapBest))
                                    }
                                    Spacer(minLength: 4)
                                    Text(TimingDisplay.stopwatchText(laps[index])
                                        .replacingOccurrences(of: ".", with: locale.decimalSeparator ?? "."))
                                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                                        .monospacedDigit()
                                }
                                GeometryReader { proxy in
                                    Capsule().fill(.secondary.opacity(0.13))
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(color)
                                                .frame(width: proxy.size.width *
                                                    TimingDisplay.countdownFraction(remaining: laps[index], total: longest))
                                        }
                                }
                                .frame(height: 3)
                                .accessibilityHidden(true)
                            }
                            .padding(.vertical, 3)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .frame(height: min(117, CGFloat(laps.count) * 32))
            }
        }
        .padding(8)
        .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
    }


}

private struct PilotDial: View {
    @Environment(\.pilotPalette) private var palette
    let value: String
    let status: LocalizedStringKey
    let fraction: Double
    let accent: Color
    let showsHand: Bool
    let activeTickOpacity: Double

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 4
                let count = min(60, max(0, Int((fraction * 60).rounded(.down))))
                let current = min(count, 59)
                let color = palette.color(showsHand ? .stopwatchRing : .timerRing)
                var background = Path()
                var painted = Path()
                var marker = Path()
                for index in 0..<60 {
                    let angle = Double(index) / 60 * .pi * 2 - .pi / 2
                    let length: CGFloat = index.isMultiple(of: 5) ? 9 : 5
                    let from = CGPoint(x: center.x + cos(angle) * (radius - length),
                                       y: center.y + sin(angle) * (radius - length))
                    let to = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                    if index == current && count < 60 && (count > 0 || activeTickOpacity < 1) {
                        marker.move(to: from); marker.addLine(to: to)
                    } else if index < count {
                        painted.move(to: from); painted.addLine(to: to)
                    } else {
                        background.move(to: from); background.addLine(to: to)
                    }
                }
                let stroke = StrokeStyle(lineWidth: 2.6, lineCap: .round)
                context.stroke(background, with: .color(accent.opacity(0.29)), style: stroke)
                context.stroke(painted, with: .color(color), style: stroke)
                context.stroke(marker, with: .color(color.opacity(activeTickOpacity)), style: stroke)
            }
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(size: value.count > 7 ? 27 : 36, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(status)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(status))
            .accessibilityValue(Text(value))
        }
        .frame(width: 166, height: 166)
        .frame(maxWidth: .infinity)
    }
}

private struct BatteryCard: View {
    @Environment(\.pilotPalette) private var palette
    let snapshot: BatterySnapshot?

    var body: some View {
        Group {
            if let snapshot {
                VStack(spacing: 4) {
                    HStack(spacing: 10) {
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(.secondary.opacity(0.56), lineWidth: 1.5)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(tint(snapshot))
                                .frame(width: CGFloat(snapshot.percentage) / 100 * 48, height: 16)
                                .padding(.leading, 3)
                        }
                        .frame(width: 54, height: 22)
                        .overlay(alignment: .trailing) {
                            Capsule().fill(.secondary.opacity(0.65))
                                .frame(width: 2, height: 7).offset(x: 3)
                        }
                        .accessibilityHidden(true)
                        Text("\(snapshot.percentage) %")
                            .font(.headline.monospacedDigit())
                    }
                    Label(modeLabel(snapshot.mode), systemImage: modeIcon(snapshot.mode))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    switch BatterySignal(percentage: snapshot.percentage, mode: snapshot.mode) {
                    case .critical:
                        Label("Akku kritisch", systemImage: "exclamationmark.circle").font(.caption2)
                    case .low:
                        Label("Akku niedrig", systemImage: "exclamationmark.circle").font(.caption2)
                    default:
                        EmptyView()
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Label("Akku nicht verfügbar", systemImage: "battery.0")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .pilotCard()
    }

    private func tint(_ snapshot: BatterySnapshot) -> Color {
        switch BatterySignal(percentage: snapshot.percentage, mode: snapshot.mode) {
        case .chargingOrFull: palette.color(snapshot.mode == .full ? .batteryFull : .batteryCharging)
        case .low: palette.color(.batteryLow)
        case .critical: palette.color(.batteryCritical)
        case .normal: palette.color(snapshot.mode == .pluggedIn ? .batteryPlugged : .batteryNormal)
        }
    }

    private func modeLabel(_ mode: BatteryPowerMode) -> LocalizedStringKey {
        switch mode {
        case .battery: "Akkubetrieb"
        case .pluggedIn: "Am Netz · lädt nicht"
        case .charging: "Wird geladen"
        case .full: "Voll geladen · am Netz"
        }
    }

    private func modeIcon(_ mode: BatteryPowerMode) -> String {
        switch mode {
        case .battery: "battery.75percent"
        case .pluggedIn: "powerplug"
        case .charging: "bolt.fill"
        case .full: "checkmark.circle.fill"
        }
    }
}

extension View {
    func pilotCard() -> some View {
        modifier(PilotCardStyle())
    }
}

private struct PilotCardStyle: ViewModifier {
    @Environment(\.pilotPalette) private var palette
    func body(content: Content) -> some View {
        content.background(palette.color(.surface).opacity(0.075), in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
#else
@main struct NotchPilotApp {
    static func main() { print("Notch-Pilot benötigt macOS 14 oder neuer.") }
}
#endif
