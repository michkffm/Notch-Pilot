import Foundation
import Observation

public enum MusicSource: String, CaseIterable, Sendable {
    case appleMusic = "music"
    case spotify

    public var bundleIdentifier: String {
        switch self {
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    public var name: String { self == .appleMusic ? "Apple Music" : "Spotify" }

    public var eventSuite: UInt32 {
        switch self {
        case .appleMusic: 0x686F6F6B // 'hook'
        case .spotify: 0x73706679 // 'spfy'
        }
    }
}

public enum MusicCommand: Equatable, Sendable {
    case playPause
    case play
    case previous
    case next
}

public enum MusicPlaybackError: Error, Equatable, Sendable {
    case notInstalled
    case launchFailed
    case notAuthorized
    case consentRequired
    case startupTimedOut
    case timedOut
    case commandFailed

    public init(appleEventStatusCode: Int) {
        switch appleEventStatusCode {
        case -1743: self = .notAuthorized // errAEEventNotPermitted
        case -1744: self = .consentRequired // errAEEventWouldRequireUserConsent
        case -1712: self = .timedOut // errAETimeout
        default: self = .commandFailed
        }
    }
}

public enum MusicOutcome: Equatable, Sendable {
    case notRunning
    case sent
    case playing
    case paused
    case stopped
    case noTrack
}

/// States declared by the supported players' Apple Event scripting dictionaries.
public enum MusicPlayerState: UInt32, Sendable {
    public static let enumerationDescriptorType: UInt32 = 0x656E756D // 'enum'

    case playing = 0x6B505350 // 'kPSP'
    case paused = 0x6B505370 // 'kPSp'
    case stopped = 0x6B505353 // 'kPSS'

    /// A player may acknowledge a toggle before updating its reported state.
    /// Read only within this explicit request. An unchanged state is not confirmation.
    public static func confirmedToggleState(
        before: UInt32?, read: () -> UInt32?, wait: () -> Void
    ) -> UInt32? {
        guard let before, Self(rawValue: before) != nil else { return nil }
        for attempt in 0..<4 {
            if attempt != 0 { wait() }
            guard let state = read(), Self(rawValue: state) != nil else { continue }
            if state != before { return state }
        }
        return nil
    }

    /// Only a stopped response to a play request needs an additional track check.
    public static func outcomeWithoutTrack(for command: MusicCommand, stateCode: UInt32?) -> MusicOutcome? {
        guard let stateCode, let state = Self(rawValue: stateCode) else { return .sent }
        switch state {
        case .playing: return .playing
        case .paused: return .paused
        case .stopped: return command == .play || command == .playPause ? nil : .stopped
        }
    }
}

/// Serializes user-initiated player actions across all visible panels.
@MainActor
@Observable
public final class MusicRequestGate {
    public static let shared = MusicRequestGate()
    private var active: UUID?
    public var isBusy: Bool { active != nil }

    public init() {}

    public func begin() -> UUID? {
        guard active == nil else { return nil }
        let ticket = UUID()
        active = ticket
        return ticket
    }

    public func end(_ ticket: UUID) {
        if active == ticket { active = nil }
    }
}

/// Only the central playback control may open Music. Nothing runs at idle.
@MainActor
public struct MusicPlayback {
    private let runningProcessID: @MainActor () -> Int32?
    private let launch: @MainActor () async throws -> Int32
    private let waitUntilReady: @MainActor (Int32) async throws -> Bool
    private let send: @MainActor (MusicCommand, Int32) async throws -> MusicOutcome

    public init(
        runningProcessID: @escaping @MainActor () -> Int32?,
        launch: @escaping @MainActor () async throws -> Int32,
        waitUntilReady: @escaping @MainActor (Int32) async throws -> Bool,
        send: @escaping @MainActor (MusicCommand, Int32) async throws -> MusicOutcome
    ) {
        self.runningProcessID = runningProcessID
        self.launch = launch
        self.waitUntilReady = waitUntilReady
        self.send = send
    }

    public func perform(_ command: MusicCommand) async throws -> MusicOutcome {
        try Task.checkCancellation()
        let target: Int32
        let outbound: MusicCommand
        if let processID = runningProcessID() {
            guard processID > 0 else { throw MusicPlaybackError.commandFailed }
            target = processID
            outbound = command
        } else {
            guard command == .playPause || command == .play else { return .notRunning }
            target = try await launch()
            guard target > 0 else { throw MusicPlaybackError.launchFailed }
            // A cold start is explicit Play, not a toggle against an unknown state.
            outbound = .play
        }
        try Task.checkCancellation()
        let readiness: Result<Bool, any Error>
        do {
            readiness = .success(try await waitUntilReady(target))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            readiness = .failure(error)
        }
        try Task.checkCancellation()
        if case .success(false) = readiness { return .notRunning }
        // A late readiness result or error belongs only to the same player.
        guard runningProcessID() == target, try readiness.get() else { return .notRunning }
        let reply: Result<MusicOutcome, any Error>
        do {
            reply = .success(try await send(outbound, target))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            reply = .failure(error)
        }
        try Task.checkCancellation()
        // Neither a late success nor a late error belongs to a replacement player.
        guard runningProcessID() == target else { return .notRunning }
        return try reply.get()
    }
}

public struct MusicVolumeReading: Equatable, Sendable {
    public let processID: Int32
    public let level: Int

    public init?(processID: Int32, level: Int) {
        guard processID > 0, (0...100).contains(level) else { return nil }
        self.processID = processID
        self.level = level
    }
}

public enum MusicVolumeUpdate: Equatable, Sendable {
    case applied(MusicVolumeReading)
    case changed(MusicVolumeReading)
    case unavailable
}

/// Targets only the same running player and checks for an external adjustment before sending a write.
@MainActor
public struct MusicVolumeAccess {
    private let runningProcessID: @MainActor () -> Int32?
    private let readLevel: @MainActor (Int32) async throws -> Int
    private let writeLevel: @MainActor (Int32, Int) async throws -> Int

    public init(
        runningProcessID: @escaping @MainActor () -> Int32?,
        readLevel: @escaping @MainActor (Int32) async throws -> Int,
        writeLevel: @escaping @MainActor (Int32, Int) async throws -> Int
    ) {
        self.runningProcessID = runningProcessID
        self.readLevel = readLevel
        self.writeLevel = writeLevel
    }

    public func read() async throws -> MusicVolumeReading? {
        guard let processID = runningProcessID(), processID > 0 else { return nil }
        guard let level = try await currentLevel(for: processID, perform: { try await readLevel(processID) }) else {
            return nil
        }
        return try validated(processID, level)
    }

    public func set(_ level: Int, using reading: MusicVolumeReading) async throws -> MusicVolumeUpdate {
        guard (0...100).contains(level) else { throw MusicPlaybackError.commandFailed }
        guard runningProcessID() == reading.processID else { return .unavailable }
        let processID = reading.processID
        guard let current = try await currentLevel(for: processID, perform: { try await readLevel(processID) }) else {
            return .unavailable
        }
        let latest = try validated(reading.processID, current)
        guard latest == reading else { return .changed(latest) }
        // A confirmed unchanged level does not need a write to the player.
        guard latest.level != level else { return .applied(latest) }
        guard let applied = try await currentLevel(for: processID, perform: { try await writeLevel(processID, level) }) else {
            return .unavailable
        }
        return .applied(try validated(processID, applied))
    }

    private func currentLevel(for processID: Int32, perform action: @MainActor () async throws -> Int) async throws -> Int? {
        try Task.checkCancellation()
        let reply: Result<Int, any Error>
        do {
            reply = .success(try await action())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            reply = .failure(error)
        }
        try Task.checkCancellation()
        // Neither the value nor an error applies to an app that has since restarted.
        guard runningProcessID() == processID else { return nil }
        return try reply.get()
    }

    private func validated(_ processID: Int32, _ level: Int) throws -> MusicVolumeReading {
        guard let reading = MusicVolumeReading(processID: processID, level: level) else {
            throw MusicPlaybackError.commandFailed
        }
        return reading
    }
}

/// Offers one-step unmute only for a mute Notch-Pilot confirmed on this player.
public struct MusicMuteMemory: Sendable {
    private var levels: [MusicSource: MusicVolumeReading] = [:]

    public init() {}

    public func restoreLevel(for source: MusicSource, current: MusicVolumeReading) -> Int? {
        guard current.level == 0, let previous = levels[source],
              previous.processID == current.processID else { return nil }
        return previous.level
    }

    public mutating func observe(
        _ current: MusicVolumeReading, for source: MusicSource,
        mutedFrom previous: MusicVolumeReading? = nil
    ) {
        guard current.level == 0 else { invalidate(source); return }
        if let previous, previous.processID == current.processID, previous.level > 0 {
            levels[source] = previous
        } else if levels[source]?.processID != current.processID {
            invalidate(source)
        }
    }

    public mutating func invalidate(_ source: MusicSource) {
        levels.removeValue(forKey: source)
    }
}
