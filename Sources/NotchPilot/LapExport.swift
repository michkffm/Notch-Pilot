#if os(macOS)
import AppKit
import Foundation
import UniformTypeIdentifiers
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
enum LapExport {
    static func save(_ splits: [Duration], format: LapCSVFormat, onCompletion: @escaping @MainActor (Bool) -> Void) {
        guard let csv = format.export(splits) else { return }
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
