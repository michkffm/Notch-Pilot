import Foundation
import PilotCore
#if os(macOS)
import AppKit
import SwiftUI

@main struct NotchPilotApp: App {
    var body: some Scene {
        MenuBarExtra("Notch-Pilot", systemImage: "timer") {
            PilotPanel()
        }
        .menuBarExtraStyle(.window)
    }
}

struct PilotPanel: View {
    @AppStorage("appearance") private var appearance = "system"
    @State private var stopwatch = Stopwatch()
    @State private var countdown = Countdown()
    @State private var epoch = ContinuousClock.now

    private var now: Duration { epoch.duration(to: .now) }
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
            Divider()
            Text("Timer").font(.subheadline.bold())
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(format(countdown.remaining(at: now), roundingUp: true))
                    .monospacedDigit().accessibilityLabel("Verbleibende Zeit")
            }
            HStack {
                ForEach([1, 5, 15], id: \.self) { minutes in
                    Button("\(minutes) min") { countdown.start(for: .seconds(minutes * 60), at: now) }
                }
                Button("Abbrechen") { countdown.cancel() }.disabled(countdown.deadline == nil)
            }
            Divider()
            Text("Stoppuhr").font(.subheadline.bold())
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(format(stopwatch.elapsed(at: now)))
                    .monospacedDigit().accessibilityLabel("Verstrichene Zeit")
            }
            HStack {
                Button(stopwatch.running ? "Stopp" : "Start") {
                    if stopwatch.running { stopwatch.stop(at: now) } else { stopwatch.start(at: now) }
                }
                Button("Runde") { stopwatch.recordLap(at: now) }.disabled(!stopwatch.running)
                Button("Zurücksetzen") { stopwatch.reset() }
            }
            if let lap = stopwatch.laps.last { Text("Letzte Runde: \(format(lap))").font(.caption) }
            Divider()
            Button("Beenden") { NSApplication.shared.terminate(nil) }
        }
        .padding(16)
        .frame(width: 330)
        .preferredColorScheme(scheme)
    }
}
#else
@main struct NotchPilotApp {
    static func main() { print("Notch-Pilot benötigt macOS 14 oder neuer.") }
}
#endif
