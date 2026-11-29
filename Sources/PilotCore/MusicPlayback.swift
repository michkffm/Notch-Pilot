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
    case timedOut
    case commandFailed
}

public enum MusicOutcome: Equatable, Sendable {
    case notRunning
    case sent
    case playing
    case paused
    case noTrack
}

/// Only the central playback control may open Music. Nothing runs at idle.
@MainActor
public struct MusicPlayback {
    private let runningProcessID: @MainActor () -> Int32?
    private let launch: @MainActor () async throws -> Int32
    private let send: @MainActor (MusicCommand, Int32) async throws -> MusicOutcome

    public init(
        runningProcessID: @escaping @MainActor () -> Int32?,
        launch: @escaping @MainActor () async throws -> Int32,
        send: @escaping @MainActor (MusicCommand, Int32) async throws -> MusicOutcome
    ) {
        self.runningProcessID = runningProcessID
        self.launch = launch
        self.send = send
    }

    public func perform(_ command: MusicCommand) async throws -> MusicOutcome {
        if let processID = runningProcessID() {
            return try await send(command, processID)
        }
        guard command == .playPause || command == .play else { return .notRunning }
        let processID = try await launch()
        try Task.checkCancellation()
        // A cold start is explicit Play, not a toggle against an unknown state.
        return try await send(.play, processID)
    }
}
