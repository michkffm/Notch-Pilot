#if os(macOS) && canImport(Translation)
import AppKit
import Foundation
import SwiftUI
import Translation
#if SWIFT_PACKAGE
import PilotCore
#endif

@available(macOS 15, *)
@MainActor
struct QuickTranslationPanel: View {
    @AppStorage("quickTranslationDirection") private var direction = QuickTranslationDirection.initial
    @State private var sourceText = ""
    @State private var output: String?
    @State private var job: QuickTranslationRequest?
    @State private var notice: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Picker("Ausgangssprache", selection: sourceSelection) { languages }
                Button {
                    direction = direction.reversed
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .accessibilityLabel("Sprachen tauschen")
                .help("Sprachen tauschen")
                Picker("Zielsprache", selection: targetSelection) { languages }
            }
            .disabled(job != nil)

            TextEditor(text: $sourceText)
                .font(.body)
                .frame(minHeight: 96)
                .padding(6)
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.25)) }
                .accessibilityLabel("Text für die Übersetzung")
                .disabled(job != nil)

            Text("Text eingeben oder selbst einfügen. macOS übersetzt auf dem Gerät und kann beim ersten Mal Sprachdateien herunterladen.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if job != nil {
                    ProgressView().controlSize(.small).accessibilityLabel("Übersetzung läuft")
                    Button("Abbrechen") { job = nil; notice = "Übersetzung abgebrochen." }
                } else {
                    Button("Übersetzen", action: begin)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                    Button("Text und Ergebnis löschen", action: clear)
                        .disabled(sourceText.isEmpty && output == nil)
                }
            }

            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }

            if let output {
                Divider()
                Text("Übersetzung").font(.headline).accessibilityAddTraits(.isHeader)
                ScrollView {
                    Text(verbatim: output)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 62, maxHeight: 150)
                Button("Übersetzung kopieren") { copy(output) }
            }
        }
        .padding(18)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 265, alignment: .topLeading)
        .background(alignment: .topLeading) {
            if let job {
                QuickTranslationWorker(job: job, completion: finish)
                    .id(job.id)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: sourceText) { _, _ in invalidateTranslation() }
        .onChange(of: direction) { _, _ in invalidateTranslation() }
        .onDisappear { clear() }
    }

    private var sourceSelection: Binding<QuickTranslationLanguage> {
        Binding(get: { direction.source }, set: { direction = direction.selectingSource($0) })
    }

    private var targetSelection: Binding<QuickTranslationLanguage> {
        Binding(get: { direction.target }, set: { direction = direction.selectingTarget($0) })
    }

    private var languages: some View {
        ForEach(QuickTranslationLanguage.allCases, id: \.self) { language in
            Text(verbatim: language.autonym).tag(language)
        }
    }

    private func begin() {
        guard job == nil else { return }
        discardResult()
        do {
            job = try QuickTranslationRequest(text: sourceText, source: direction.source, target: direction.target)
        } catch let problem as QuickTranslationInputError {
            switch problem {
            case .empty: notice = "Geben Sie zuerst einen Text ein."
            case .tooLong: notice = "Der Text ist zu lang. Teilen Sie ihn in kürzere Abschnitte."
            case .sameLanguage: notice = "Wählen Sie zwei verschiedene Sprachen."
            }
        } catch {
            notice = "Die Übersetzung konnte nicht gestartet werden."
        }
    }

    private func finish(_ id: UUID, _ result: QuickTranslationWorker.Outcome) {
        guard let request = job, request.id == id else { return }
        job = nil
        // Delivery can beat SwiftUI's change callback, for example when
        // another translation window changes the shared language setting.
        guard request.matches(text: sourceText, direction: direction) else { return }
        switch result {
        case .translated(let text): output = text
        case .unsupported: notice = "Diese Sprachkombination wird von macOS nicht unterstützt."
        case .cancelled: notice = "Übersetzung abgebrochen."
        case .failed: notice = "Übersetzung fehlgeschlagen. Prüfen Sie die Sprachdateien in den Systemeinstellungen unter Sprache & Region."
        }
    }

    private func discardResult() {
        output = nil
        notice = nil
    }

    private func invalidateTranslation() {
        job = nil
        discardResult()
    }

    private func clear() {
        sourceText = ""
        invalidateTranslation()
    }

    private func copy(_ text: String) {
        // A deliberate user action. Exclude the text from Notch-Pilot's optional clipboard history.
        let item = NSPasteboardItem()
        guard item.setString(text, forType: .string),
              item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        else { notice = "Die Übersetzung konnte nicht kopiert werden."; return }
        let board = NSPasteboard.general
        board.clearContents()
        notice = board.writeObjects([item]) ? "Übersetzung kopiert." : "Die Übersetzung konnte nicht kopiert werden."
    }
}

@available(macOS 15, *)
private struct QuickTranslationWorker: View {
    enum Outcome: Sendable {
        case translated(String), unsupported, cancelled, failed
    }

    let job: QuickTranslationRequest
    let completion: @MainActor (UUID, Outcome) -> Void
    @State private var configuration: TranslationSession.Configuration?

    init(job: QuickTranslationRequest, completion: @escaping @MainActor (UUID, Outcome) -> Void) {
        self.job = job
        self.completion = completion
        _configuration = State(initialValue: .init(source: job.source.appleLanguage, target: job.target.appleLanguage))
    }

    var body: some View {
        let request = job
        let finish = completion
        Color.clear
            .translationTask(configuration) { @Sendable session in
                let result: Outcome
                let availability = LanguageAvailability()
                let status = await availability.status(from: request.source.appleLanguage, to: request.target.appleLanguage)
                guard !Task.isCancelled else { return }
                if status == .unsupported {
                    result = .unsupported
                } else {
                    do {
                        let response = try await session.translate(request.text)
                        result = .translated(response.targetText)
                    } catch {
                        result = error is CancellationError || (error as? CocoaError)?.code == .userCancelled
                            ? .cancelled : .failed
                    }
                }
                guard !Task.isCancelled else { return }
                await finish(request.id, result)
            }
    }
}

private extension QuickTranslationLanguage {
    var autonym: String {
        switch self {
        case .german: "Deutsch"
        case .english: "English"
        case .french: "Français"
        case .spanish: "Español"
        }
    }

    var appleLanguage: Locale.Language { Locale.Language(identifier: rawValue) }
}
#endif
