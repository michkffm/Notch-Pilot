#if os(macOS)
import AppKit
import Foundation
import UniformTypeIdentifiers
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
enum LapExport {
    static func save(_ splits: [Duration], onCompletion: @escaping @MainActor (Bool) -> Void) {
        let intervals = TimingDisplay.lapIntervals(splits)
        guard !intervals.isEmpty else { return }
        let fastest = intervals.indices.min { intervals[$0] < intervals[$1] }
        var rows = ["lap,lap_seconds,total_seconds,best_lap"]
        for index in intervals.indices {
            let lap = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), TimingDisplay.seconds(intervals[index]))
            let total = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), TimingDisplay.seconds(splits[index]))
            rows.append("\(index + 1),\(lap),\(total),\(index == fastest ? 1 : 0)")
        }
        let csv = rows.joined(separator: "\r\n") + "\r\n"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Notch-Pilot-Runden.csv"
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                do {
                    try csv.write(to: url, atomically: true, encoding: .utf8)
                    onCompletion(true)
                } catch {
                    onCompletion(false)
                }
            }
        }
    }
}
#endif
