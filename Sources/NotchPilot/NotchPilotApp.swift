import Foundation
#if SWIFT_PACKAGE
import PilotCore
#endif
#if os(macOS)
import AppKit
import SwiftUI

@main struct NotchPilotApp: App {
    var body: some Scene {
        MenuBarExtra("Notch-Pilot", systemImage: "timer") {
            PilotPanel(time: PilotTimeModel.shared)
        }
        .menuBarExtraStyle(.window)
    }
}

struct PilotPanel: View {
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(PilotTimeModel.completionSoundKey) private var timerSound = true
    let time: PilotTimeModel
    @State private var battery: BatterySnapshot?

    private var scheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }
    private func format(_ time: Duration, roundingUp: Bool = false) -> String {
        let parts = time.components
        let total = max(0, parts.seconds + (roundingUp && parts.attoseconds > 0 ? 1 : 0))
        return String(format: "%lld:%02lld", total / 60, total % 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Notch-Pilot", systemImage: "timer").font(.headline)
            Picker("Design", selection: $appearance) {
                Text("System").tag("system")
                Text("Hell").tag("light")
                Text("Dunkel").tag("dark")
            }.pickerStyle(.segmented)
            HStack {
                if let battery {
                    Label("Akku: \(battery.percentage) %", systemImage: "battery.75")
                    if battery.isCharging {
                        Text("Lädt").foregroundStyle(.secondary)
                    } else if battery.isPluggedIn {
                        Text("Am Strom").foregroundStyle(.secondary)
                    }
                } else {
                    Label("Akku nicht verfügbar", systemImage: "battery.0")
                }
                Spacer()
                Button { battery = BatterySnapshot.read() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Akkustand aktualisieren")
            }
            .font(.subheadline)
            Divider()
            Text("Timer").font(.subheadline.bold())
            if time.timerFinished {
                Label("Abgelaufen", systemImage: "checkmark.circle")
                    .accessibilityLabel("Timer abgelaufen")
            } else if time.timerDeadline != nil {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(format(time.timerRemaining, roundingUp: true))
                        .monospacedDigit().accessibilityLabel("Verbleibende Zeit")
                }
            } else {
                Text("0:00").monospacedDigit().accessibilityLabel("Kein Timer aktiv")
            }
            HStack {
                ForEach([1, 5, 15], id: \.self) { minutes in
                    Button("\(minutes) min") { time.startTimer(minutes: minutes) }
                }
                Button(time.timerFinished ? "Ausblenden" : "Abbrechen") { time.cancelTimer() }
                    .disabled(!time.timerFinished && time.timerDeadline == nil)
            }
            Toggle("Ton beim Ablauf", isOn: $timerSound).font(.caption)
            Divider()
            Text("Stoppuhr").font(.subheadline.bold())
            if time.stopwatchRunning {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(format(time.stopwatchElapsed))
                        .monospacedDigit().accessibilityLabel("Verstrichene Zeit")
                }
            } else {
                Text(format(time.stopwatchElapsed))
                    .monospacedDigit().accessibilityLabel("Verstrichene Zeit")
            }
            HStack {
                Button(time.stopwatchRunning ? "Stopp" : "Start") {
                    if time.stopwatchRunning { time.stopStopwatch() } else { time.startStopwatch() }
                }
                Button("Runde") { time.recordLap() }.disabled(!time.stopwatchRunning)
                Button("Zurücksetzen") { time.resetStopwatch() }
            }
            if let lap = time.latestLap { Text("Letzte Runde: \(format(lap))").font(.caption) }
            Divider()
            Button("Beenden") { NSApplication.shared.terminate(nil) }
        }
        .padding(16)
        .frame(width: 330)
        .preferredColorScheme(scheme)
        .onAppear { battery = BatterySnapshot.read() }
    }
}
#else
@main struct NotchPilotApp {
    static func main() { print("Notch-Pilot benötigt macOS 14 oder neuer.") }
}
#endif
