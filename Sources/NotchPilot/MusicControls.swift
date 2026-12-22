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
        waitUntilReady: { processID in
            let deadline = ContinuousClock.now + .seconds(4)
            while true {
                try Task.checkCancellation()
                guard let player = NSRunningApplication(processIdentifier: processID),
                      player.bundleIdentifier == bundleID, !player.isTerminated else { return false }
                if player.isFinishedLaunching { return true }
                guard ContinuousClock.now < deadline else { throw MusicPlaybackError.startupTimedOut }
                // Only during this explicit action while the player is starting.
                try await Task.sleep(for: .milliseconds(100))
            }
        },
        send: { command, processID in
            guard let running = NSRunningApplication(processIdentifier: processID),
                  running.bundleIdentifier == bundleID, !running.isTerminated else {
                return .notRunning
            }
            return try await send(command, to: processID, source: source)
        }
        )
    }

    static func volume(for source: MusicSource) -> MusicVolumeAccess {
        let bundleID = source.bundleIdentifier
        return MusicVolumeAccess(
            runningProcessID: {
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                    .first { !$0.isTerminated }?.processIdentifier
            },
            readLevel: { try await requestVolume(for: $0, source: source, newLevel: nil) },
            writeLevel: { try await requestVolume(for: $0, source: source, newLevel: $1) }
        )
    }

    private static func requestVolume(for processID: Int32, source: MusicSource, newLevel: Int?) async throws -> Int {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int, any Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    try exchangeVolume(for: processID, source: source, newLevel: newLevel)
                })
            }
        }
    }

    private nonisolated static func exchangeVolume(for processID: Int32, source: MusicSource, newLevel: Int?) throws -> Int {
        // Recheck after the queue hop, before building a PID-targeted Apple Event.
        guard isRunning(processID, source: source) else { throw MusicPlaybackError.commandFailed }
        let target = NSAppleEventDescriptor(processIdentifier: processID)
        let soundVolume: UInt32 = 0x70566F6C // 'pVol', application sound volume (not system volume)
        do {
            if let newLevel {
                let event = NSAppleEventDescriptor(eventClass: 0x636F7265, eventID: 0x73657464, // 'core', 'setd'
                    targetDescriptor: target, returnID: -1, transactionID: 0)
                event.setParam(try propertySpecifier(soundVolume), forKeyword: 0x2D2D2D2D) // '----'
                event.setParam(NSAppleEventDescriptor(int32: Int32(newLevel)), forKeyword: 0x64617461) // 'data'
                _ = try rawReply(event, timeout: 5)
                guard isRunning(processID, source: source) else { throw MusicPlaybackError.commandFailed }
            }
            let value = try property(soundVolume, target: target)
            guard let integer = value.coerce(toDescriptorType: 0x6C6F6E67) else { // 'long'
                throw MusicPlaybackError.commandFailed
            }
            return Int(integer.int32Value)
        } catch let failure as MusicPlaybackError {
            throw failure
        } catch let failure as NSError {
            guard failure.domain == NSOSStatusErrorDomain else { throw MusicPlaybackError.commandFailed }
            throw MusicPlaybackError(appleEventStatusCode: failure.code)
        }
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

    private nonisolated static func isRunning(_ processID: Int32, source: MusicSource) -> Bool {
        guard processID > 0, let application = NSRunningApplication(processIdentifier: processID) else { return false }
        return application.bundleIdentifier == source.bundleIdentifier && !application.isTerminated
    }

    private nonisolated static func sendAndWait(_ command: MusicCommand, to processID: Int32, source: MusicSource) throws -> MusicOutcome {
        guard isRunning(processID, source: source) else { return .notRunning }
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
        func playbackState(timeout: TimeInterval) -> UInt32? {
            guard isRunning(processID, source: source),
                  let state = try? property(0x70506C53, target: target, timeout: timeout), // 'pPlS'
                  state.descriptorType == MusicPlayerState.enumerationDescriptorType else { return nil } // 'enum'
            return state.enumCodeValue
        }
        let before = command == .playPause ? playbackState(timeout: 0.4) : nil
        guard isRunning(processID, source: source) else { return .notRunning }
        _ = try exchange(event, timeout: command == .play ? 20 : 10)

        guard isRunning(processID, source: source) else { return .notRunning }
        let stateCode = command == .playPause
            ? MusicPlayerState.confirmedToggleState(before: before,
                  read: { playbackState(timeout: 0.4) }, wait: { Thread.sleep(forTimeInterval: 0.12) })
            : playbackState(timeout: 2)
        guard isRunning(processID, source: source) else { return .notRunning }
        if let outcome = MusicPlayerState.outcomeWithoutTrack(for: command, stateCode: stateCode) { return outcome }
        guard isRunning(processID, source: source) else { return .notRunning }
        return currentTrack(target: target) == .missing ? .noTrack : .stopped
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

    private nonisolated static func propertySpecifier(_ id: UInt32) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: 0x70726F70), forKeyword: 0x77616E74) // 'prop', 'want'
        record.setDescriptor(NSAppleEventDescriptor(enumCode: 0x70726F70), forKeyword: 0x666F726D) // 'prop', 'form'
        record.setDescriptor(NSAppleEventDescriptor(typeCode: id), forKeyword: 0x73656C64) // 'seld'
        record.setDescriptor(NSAppleEventDescriptor.null(), forKeyword: 0x66726F6D) // 'from'
        guard let specifier = record.coerce(toDescriptorType: 0x6F626A20) else { // 'obj '
            throw MusicPlaybackError.commandFailed
        }
        return specifier
    }

    private nonisolated static func property(_ id: UInt32, target: NSAppleEventDescriptor, timeout: TimeInterval = 2) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: 0x636F7265, eventID: 0x67657464, // 'core', 'getd'
            targetDescriptor: target, returnID: -1, transactionID: 0)
        event.setParam(try propertySpecifier(id), forKeyword: 0x2D2D2D2D) // '----'
        let reply = try rawReply(event, timeout: timeout)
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
            throw MusicPlaybackError(appleEventStatusCode: error.code)
        }
    }

    private nonisolated static func rawReply(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        let reply = try event.sendEvent(options: .defaultOptions, timeout: timeout)
        if let code = reply.paramDescriptor(forKeyword: 0x6572726E)?.int32Value, code != 0 { // 'errn'
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
        }
        return reply
    }

}

@MainActor
struct MusicControls: View {
    @AppStorage("musicSource") private var source = MusicSource.appleMusic
    @State private var requestGate = MusicRequestGate.shared
    @State private var pending = false
    @State private var outcome: MusicOutcome?
    @State private var error: MusicPlaybackError?
    @State private var volumeOpen = false
    @State private var volumePending = false
    @State private var volumeReading: MusicVolumeReading?
    @State private var draftVolume = 0.0
    @State private var volumeMessage: LocalizedStringKey?
    @State private var muteMemory = MusicMuteMemory()

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(source == .spotify ? Color.green : Color.pink)
                    .frame(width: 32, height: 32)
                    .background((source == .spotify ? Color.green : Color.pink).opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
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
                Spacer(minLength: 4)
                transport(.previous, symbol: "backward.end.fill", label: "Vorheriger Titel")
                transport(.playPause, symbol: primarySymbol, label: "Wiedergabe oder Pause", prominent: true)
                transport(.next, symbol: "forward.end.fill", label: "Nächster Titel")
                Button {
                    volumeOpen.toggle()
                    if volumeOpen { performVolume() }
                    else { volumeReading = nil; volumeMessage = nil }
                } label: {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 26, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Player-Lautstärke")
                .help("Player-Lautstärke")
                .accessibilityAddTraits(volumeOpen ? .isSelected : [])
            }
            .disabled(requestGate.isBusy)

            if volumeOpen { volumeControls }

            if let error {
                Text(message(for: error)).font(.caption).foregroundStyle(.secondary)
            } else if outcome == .noTrack {
                Text("Kein Titel geladen. Wählen Sie zuerst einen Titel im Player.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if outcome == .notRunning {
                Text("Player ist geschlossen").font(.caption).foregroundStyle(.secondary)
            } else if outcome == .sent {
                Text("Befehl gesendet. Wiedergabestatus nicht bestätigt.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .pilotCard()
        .onChange(of: source) { _, _ in
            outcome = nil
            error = nil
            volumeOpen = false
            volumeReading = nil
            volumeMessage = nil
        }
    }

    private var volumeControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let volumeReading {
                let restore = muteMemory.restoreLevel(for: source, current: volumeReading)
                HStack(spacing: 6) {
                    Button {
                        if volumeReading.level > 0 { performVolume(0) }
                        else if let restore { performVolume(restore) }
                    } label: {
                        Image(systemName: volumeReading.level == 0 ? "speaker.slash.fill" : "speaker.fill")
                            .frame(width: 21)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text(volumeReading.level == 0 ? LocalizedStringKey("Ton wieder einschalten") : LocalizedStringKey("Stummschalten")))
                    .disabled(volumeReading.level == 0 && restore == nil)
                    Slider(value: $draftVolume, in: 0...100, step: 1) {
                        Text("Player-Lautstärke")
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(draftVolume / 100, format: .percent.precision(.fractionLength(0))))
                    Text(draftVolume / 100, format: .percent.precision(.fractionLength(0)))
                        .font(.caption.monospacedDigit())
                        .frame(minWidth: 35, alignment: .trailing)
                    Button("Anwenden") { performVolume(Int(draftVolume)) }
                        .disabled(Int(draftVolume) == volumeReading.level)
                }
                .disabled(requestGate.isBusy)
            }
            if volumePending {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Player-Lautstärke")
            } else if let volumeMessage {
                Text(volumeMessage).font(.caption).foregroundStyle(.secondary)
            }
            if !volumePending && volumeReading == nil {
                Button("Player-Lautstärke erneut prüfen") { performVolume() }
                    .controlSize(.small)
                    .disabled(requestGate.isBusy)
            }
        }
        .padding(.vertical, 2)
    }

    private func performVolume(_ target: Int? = nil) {
        guard let ticket = requestGate.begin() else { return }
        let selected = source
        let before = volumeReading
        volumePending = true
        volumeMessage = nil
        Task { @MainActor in
            defer {
                volumePending = false
                requestGate.end(ticket)
            }
            do {
                guard selected == source, volumeOpen else { return }
                let access = DesktopMusic.volume(for: selected)
                let result: MusicVolumeReading?
                let externallyChanged: Bool
                if let target, let before {
                    switch try await access.set(target, using: before) {
                    case let .applied(value):
                        result = value
                        externallyChanged = false
                    case let .changed(value):
                        result = value
                        externallyChanged = true
                    case .unavailable:
                        result = nil
                        externallyChanged = false
                    }
                } else {
                    result = try await access.read()
                    externallyChanged = false
                }
                guard selected == source, volumeOpen else { return }
                if let result {
                    if externallyChanged {
                        muteMemory.invalidate(selected)
                    } else {
                        muteMemory.observe(result, for: selected, mutedFrom: target == 0 ? before : nil)
                    }
                    volumeReading = result
                    draftVolume = Double(result.level)
                    if externallyChanged {
                        volumeMessage = "Die Player-Lautstärke wurde geändert. Bitte wählen Sie den Pegel erneut."
                    } else if let target, target != result.level {
                        volumeMessage = "Der Player hat einen anderen Wert zurückgegeben."
                    }
                } else {
                    muteMemory.invalidate(selected)
                    volumeReading = nil
                    volumeMessage = "Öffnen Sie den ausgewählten Player und prüfen Sie die Lautstärke erneut."
                }
            } catch {
                guard selected == source, volumeOpen else { return }
                muteMemory.invalidate(selected)
                volumeReading = nil // Do not keep a possibly stale value after a failed read or write.
                if let failure = error as? MusicPlaybackError, failure == .notAuthorized || failure == .consentRequired {
                    volumeMessage = message(for: failure)
                } else {
                    volumeMessage = "Die Player-Lautstärke konnte nicht geprüft werden."
                }
            }
        }
    }

    private var primarySymbol: String {
        switch outcome {
        case .playing: "pause.fill"
        case .paused, .stopped, .notRunning, .noTrack: "play.fill"
        default: "playpause.fill"
        }
    }

    private func transport(
        _ command: MusicCommand, symbol: String, label: LocalizedStringKey, prominent: Bool = false
    ) -> some View {
        Button { perform(command) } label: {
            Group {
                if prominent && pending {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: prominent ? 16 : 13, weight: .semibold))
                }
            }
            .frame(width: prominent ? 44 : 32, height: 34)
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
        guard let ticket = requestGate.begin() else { return }
        let selected = source
        pending = true
        outcome = nil
        error = nil
        Task { @MainActor in
            defer {
                pending = false
                requestGate.end(ticket)
            }
            do {
                guard selected == source else { return }
                let next = try await DesktopMusic.playback(for: selected).perform(command)
                guard selected == source else { return }
                outcome = next
            } catch let failure as MusicPlaybackError {
                guard selected == source else { return }
                outcome = nil
                error = failure
            } catch is CancellationError {
                // The request was deliberately cancelled.
            } catch {
                guard selected == source else { return }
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
        case .consentRequired: "macOS hat die Player-Steuerung noch nicht freigegeben. Bestätigen Sie die Freigabe, falls macOS danach fragt."
        case .startupTimedOut: "Der Player war noch nicht bereit. Öffnen Sie ihn und versuchen Sie es erneut."
        case .timedOut: "Der Player hat nicht rechtzeitig geantwortet. Prüfen Sie vor dem Wiederholen, ob der Befehl ausgeführt wurde."
        case .commandFailed: "Der Player konnte den Befehl nicht ausführen. Prüfen Sie die Warteschlange."
        }
    }
}
#endif
