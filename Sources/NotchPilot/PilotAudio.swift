#if os(macOS)
import AppKit
import AVFoundation
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

enum AudioKeys {
    static let cadence = "announceEverySeconds"
    static let final = "announceFinalSeconds"
    static let laps = "announceLapSplits"
    static let phases = "announceTrainingPhases"
    static let tone = "timerToneName"
}

@MainActor
final class PilotAudio {
    static let shared = PilotAudio()
    private var speaker: AVSpeechSynthesizer?
    private var sound: NSSound?

    func silence() { speaker?.stopSpeaking(at: .immediate) }

    func chime(tone: String? = nil) {
        let name = tone ?? UserDefaults.standard.string(forKey: AudioKeys.tone) ?? "system"
        sound?.stop()
        sound = nil
        if name != "system", let selected = NSSound(named: NSSound.Name(name)) {
            sound = selected
            selected.play()
        } else {
            NSSound.beep()
        }
    }

    func remaining(_ seconds: Int, short: Bool) {
        if short { speak(String(seconds), fast: true); return }
        if seconds.isMultiple(of: 60) {
            let count = seconds / 60
            if count == 1 {
                speak(words(de: "Noch eine Minute.", en: "One minute remaining.",
                            fr: "Encore une minute.", es: "Queda un minuto."))
            } else {
                speak(words(de: "Noch \(count) Minuten.", en: "\(count) minutes remaining.",
                            fr: "Encore \(count) minutes.", es: "Quedan \(count) minutos."))
            }
            return
        }
        speak(words(
            de: "Noch \(seconds) Sekunden.", en: "\(seconds) seconds remaining.",
            fr: "Encore \(seconds) secondes.", es: "Quedan \(seconds) segundos."
        ))
    }

    func lap(_ interval: Duration) {
        let value = String(format: "%.1f", locale: Locale(identifier: language), TimingDisplay.seconds(interval))
        speak(words(de: "Runde: \(value) Sekunden.", en: "Lap: \(value) seconds.",
                    fr: "Tour : \(value) secondes.", es: "Vuelta: \(value) segundos."))
    }

    func phase(_ next: TrainingPlan.Phase?) {
        if let next {
            switch next.kind {
            case .work:
                speak(words(de: "Belastung, Runde \(next.round).", en: "Work, round \(next.round).",
                            fr: "Effort, tour \(next.round).", es: "Esfuerzo, vuelta \(next.round)."))
            case .preparation:
                speak(words(de: "Bereit machen.", en: "Get ready.", fr: "Préparez-vous.", es: "Prepárate."))
            case .rest:
                speak(words(de: "Pause.", en: "Rest.", fr: "Repos.", es: "Descanso."))
            }
        } else {
            speak(words(de: "Training beendet.", en: "Training complete.",
                        fr: "Entraînement terminé.", es: "Entrenamiento terminado."))
        }
    }

    private var language: String { UserDefaults.standard.string(forKey: "pilotLanguage") ?? "de" }

    private func words(de: String, en: String, fr: String, es: String) -> String {
        switch language {
        case "en": en
        case "fr": fr
        case "es": es
        default: de
        }
    }

    private func speak(_ text: String, fast: Bool = false) {
        let service = speaker ?? AVSpeechSynthesizer()
        speaker = service
        if service.isSpeaking { service.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        let voices = ["de": "de-DE", "en": "en-US", "fr": "fr-FR", "es": "es-ES"]
        utterance.voice = AVSpeechSynthesisVoice(language: voices[language] ?? "de-DE")
        utterance.rate = fast ? 0.54 : AVSpeechUtteranceDefaultSpeechRate
        service.speak(utterance)
    }
}

struct AudioSettingsPanel: View {
    @AppStorage(PilotTimeModel.completionSoundKey) private var timerSound = true
    @AppStorage(AudioKeys.cadence) private var cadence = 0
    @AppStorage(AudioKeys.final) private var finalCountdown = 0
    @AppStorage(AudioKeys.laps) private var announceLaps = false
    @AppStorage(AudioKeys.phases) private var announcePhases = false
    @AppStorage(AudioKeys.tone) private var tone = "system"
    let time: PilotTimeModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("Töne & Ansagen", systemImage: "speaker.wave.2").font(.headline)
                Spacer()
                Button("Fertig", action: close)
            }
            Toggle("Ton beim Timerablauf", isOn: $timerSound)
            Picker("Signalton", selection: $tone) {
                Text("System").tag("system")
                ForEach(["Glass", "Ping", "Pop", "Submarine"], id: \.self) { name in
                    Text(verbatim: name).tag(name)
                }
            }
            .disabled(!timerSound)
            Button("Signalton testen") {
                PilotAudio.shared.chime(tone: tone)
            }
            .controlSize(.small)
            .disabled(!timerSound)
            Picker("Ansageabstand", selection: $cadence) {
                Text("Aus").tag(0)
                Text("5 Sekunden").tag(5)
                Text("10 Sekunden").tag(10)
                Text("30 Sekunden").tag(30)
                Text("1 Minute").tag(60)
                Text("2 Minuten").tag(120)
                Text("5 Minuten").tag(300)
                if ![0, 5, 10, 30, 60, 120, 300].contains(cadence) {
                    Text("\(cadence) Sek.").tag(cadence)
                }
            }
            HStack {
                Text("Eigener Abstand in Sekunden")
                TextField("Sekunden", value: $cadence, format: .number).frame(maxWidth: 72)
            }
            Stepper("Letzte \(finalCountdown) Sekunden mitzählen", value: $finalCountdown, in: 0...30)
            Toggle("Rundenzeiten ansagen", isOn: $announceLaps)
            Toggle("Trainingsphasen ansagen", isOn: $announcePhases)
        }
        .padding(12)
        .pilotCard()
        .onChange(of: cadence) { _, _ in time.refreshCues() }
        .onChange(of: finalCountdown) { _, _ in time.refreshCues() }
    }
}
#endif
