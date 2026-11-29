#if os(macOS)
import AppKit
import Foundation
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
private enum DesktopMusic {
    static func playback(for source: MusicSource) -> MusicPlayback {
        let bundleID = source.bundleIdentifier
        return MusicPlayback(
        runningProcessID: {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first { !$0.isTerminated }?.processIdentifier
        },
        launch: {
            let workspace = NSWorkspace.shared
            guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
                throw MusicPlaybackError.notInstalled
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.promptsUserIfNeeded = false
            configuration.allowsRunningApplicationSubstitution = false
            let application: NSRunningApplication
            do {
                application = try await workspace.openApplication(at: url, configuration: configuration)
            } catch {
                throw MusicPlaybackError.launchFailed
            }
            guard application.bundleIdentifier == bundleID, application.processIdentifier > 0,
                  !application.isTerminated else {
                throw MusicPlaybackError.launchFailed
            }
            return application.processIdentifier
        },
        send: { command, processID in
            try await send(command, to: processID, source: source)
        }
        )
    }

    private static func send(_ command: MusicCommand, to processID: Int32, source: MusicSource) async throws -> MusicOutcome {
        // Waiting for Apple Events (including the first-use prompt) must not
        // block the panel or the timer. No descriptor crosses this queue boundary.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<MusicOutcome, any Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try sendAndWait(command, to: processID, source: source) })
            }
        }
    }

    private nonisolated static func sendAndWait(_ command: MusicCommand, to processID: Int32, source: MusicSource) throws -> MusicOutcome {
        // Four-character codes from the installed Music scripting dictionary.
        let commandID: UInt32
        switch command {
        case .play: commandID = 0x506C6179 // 'Play'
        case .playPause: commandID = 0x506C5073 // 'PlPs'
        case .previous: commandID = 0x50726576 // 'Prev'
        case .next: commandID = 0x4E657874 // 'Next'
        }
        let target = NSAppleEventDescriptor(processIdentifier: processID)
        let event = NSAppleEventDescriptor(eventClass: source.eventSuite, eventID: commandID,
            targetDescriptor: target, returnID: -1, transactionID: 0)
        _ = try exchange(event, timeout: command == .play ? 20 : 10)

        // The middle button reflects the last command result, not a periodic check.
        guard let state = try? property(0x70506C53, target: target) else { return .sent } // 'pPlS'
        if state.enumCodeValue == 0x6B505350 { return .playing } // 'kPSP'
        if command == .play || command == .playPause {
            switch currentTrack(target: target) {
            case .missing: return .noTrack
            case .present: return .paused
            case .unknown: return .sent
            }
        }
        return .paused
    }

    private enum TrackPresence { case missing, present, unknown }

    private nonisolated static func currentTrack(target: NSAppleEventDescriptor) -> TrackPresence {
        do {
            let track = try property(0x7054726B, target: target) // 'pTrk'
            return track.descriptorType == 0x6E756C6C ? .missing : .present // 'null'
        } catch let error as NSError {
            return error.domain == NSOSStatusErrorDomain && error.code == -1728 ? .missing : .unknown
        }
    }

    private nonisolated static func property(_ id: UInt32, target: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: 0x70726F70), forKeyword: 0x77616E74) // 'prop', 'want'
        record.setDescriptor(NSAppleEventDescriptor(enumCode: 0x70726F70), forKeyword: 0x666F726D) // 'prop', 'form'
        record.setDescriptor(NSAppleEventDescriptor(typeCode: id), forKeyword: 0x73656C64) // 'seld'
        record.setDescriptor(NSAppleEventDescriptor.null(), forKeyword: 0x66726F6D) // 'from'
        guard let specifier = record.coerce(toDescriptorType: 0x6F626A20) else { // 'obj '
            throw MusicPlaybackError.commandFailed
        }
        let event = NSAppleEventDescriptor(eventClass: 0x636F7265, eventID: 0x67657464, // 'core', 'getd'
            targetDescriptor: target, returnID: -1, transactionID: 0)
        event.setParam(specifier, forKeyword: 0x2D2D2D2D) // '----'
        let reply = try rawReply(event, timeout: 2)
        guard let value = reply.paramDescriptor(forKeyword: 0x2D2D2D2D) else {
            throw MusicPlaybackError.commandFailed
        }
        return value
    }

    private nonisolated static func exchange(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        do {
            return try rawReply(event, timeout: timeout)
        } catch let error as NSError {
            guard error.domain == NSOSStatusErrorDomain else { throw MusicPlaybackError.commandFailed }
            throw playbackError(code: error.code)
        }
    }

    private nonisolated static func rawReply(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        let reply = try event.sendEvent(options: .defaultOptions, timeout: timeout)
        if let code = reply.paramDescriptor(forKeyword: 0x6572726E)?.int32Value, code != 0 { // 'errn'
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
        }
        return reply
    }

    private nonisolated static func playbackError(code: Int) -> MusicPlaybackError {
        switch code {
        case -1743: .notAuthorized // errAEEventNotPermitted
        case -1712: .timedOut // errAETimeout
        default: .commandFailed
        }
    }
}

struct MusicControls: View {
    @AppStorage("musicSource") private var source = MusicSource.appleMusic
    @State private var pending = false
    @State private var outcome: MusicOutcome?
    @State private var error: MusicPlaybackError?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(source == .spotify ? Color.green : Color.pink)
                    .frame(width: 32, height: 32)
                    .background((source == .spotify ? Color.green : Color.pink).opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Menu {
                        Picker("Player auswählen", selection: $source) {
                            Text("Apple Music").tag(MusicSource.appleMusic)
                            Text("Spotify").tag(MusicSource.spotify)
                        }
                    } label: {
                        Text(verbatim: source.name)
                            .font(.subheadline.weight(.semibold))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Player auswählen")
                    .accessibilityValue(source.name)
                    Text(pending ? "Einen Moment …" : transportStatus)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                transport(.previous, symbol: "backward.end.fill", label: "Vorheriger Titel")
                transport(.playPause, symbol: primarySymbol, label: "Wiedergabe oder Pause", prominent: true)
                transport(.next, symbol: "forward.end.fill", label: "Nächster Titel")
            }
            .disabled(pending)

            if let error {
                Text(message(for: error)).font(.caption).foregroundStyle(.secondary)
            } else if outcome == .noTrack {
                Text("Kein Titel geladen. Wählen Sie zuerst einen Titel im Player.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .pilotCard()
        .onChange(of: source) { _, _ in
            outcome = nil
            error = nil
        }
    }

    private var primarySymbol: String {
        switch outcome {
        case .playing: "pause.fill"
        case .paused, .notRunning, .noTrack: "play.fill"
        default: "playpause.fill"
        }
    }

    private var transportStatus: LocalizedStringKey {
        switch outcome {
        case .playing: "Wiedergabe"
        case .paused: "Pausiert"
        case .notRunning: "Player ist geschlossen"
        case .noTrack: "Kein Titel geladen"
        default: "Wiedergabesteuerung"
        }
    }

    private func transport(
        _ command: MusicCommand, symbol: String, label: LocalizedStringKey, prominent: Bool = false
    ) -> some View {
        Button { perform(command) } label: {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 16 : 13, weight: .semibold))
                .frame(width: prominent ? 40 : 26, height: 34)
                .background(
                    prominent ? Color.primary.opacity(0.10) : .clear,
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .help(Text(label))
    }

    private func perform(_ command: MusicCommand) {
        guard !pending else { return }
        pending = true
        error = nil
        Task { @MainActor in
            defer { pending = false }
            do {
                outcome = try await DesktopMusic.playback(for: source).perform(command)
            } catch let failure as MusicPlaybackError {
                outcome = nil
                error = failure
            } catch is CancellationError {
                // The request was deliberately cancelled.
            } catch {
                outcome = nil
                self.error = .commandFailed
            }
        }
    }

    private func message(for error: MusicPlaybackError) -> LocalizedStringKey {
        switch error {
        case .notInstalled: "Der gewählte Player ist nicht installiert."
        case .launchFailed: "Der gewählte Player konnte nicht geöffnet werden."
        case .notAuthorized: "Erlauben Sie die Steuerung des Players in Systemeinstellungen → Datenschutz & Sicherheit → Automation."
        case .timedOut: "Der Player hat nicht rechtzeitig geantwortet. Versuchen Sie es erneut."
        case .commandFailed: "Der Player konnte den Befehl nicht ausführen. Prüfen Sie die Warteschlange."
        }
    }
}
#endif
