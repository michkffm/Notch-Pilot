import XCTest
@testable import PilotCore

final class MusicPlaybackTests: XCTestCase {
    func testPlayersUseDifferentAppTargetsAndEventSuites() {
        XCTAssertEqual(MusicSource.appleMusic.bundleIdentifier, "com.apple.Music")
        XCTAssertEqual(MusicSource.spotify.bundleIdentifier, "com.spotify.client")
        XCTAssertNotEqual(MusicSource.appleMusic.eventSuite, MusicSource.spotify.eventSuite)
    }

    @MainActor
    func testPlayWithClosedMusicLaunchesBeforeSendingOnce() async throws {
        let stub = MusicStub(running: nil)
        let result = try await stub.playback.perform(.playPause)
        XCTAssertEqual(result, .playing)
        XCTAssertEqual(stub.calls, [.read, .launch, .send(.play, 42)])
    }

    @MainActor
    func testToggleAndSkipsUseRunningProcessWithoutLaunching() async throws {
        let stub = MusicStub(running: 88)
        for command in [MusicCommand.playPause, .next, .previous] {
            _ = try await stub.playback.perform(command)
        }
        XCTAssertEqual(stub.calls, [.read, .send(.playPause, 88), .read, .send(.next, 88), .read, .send(.previous, 88)])
    }

    @MainActor
    func testSkipsLeaveClosedMusicAlone() async throws {
        let stub = MusicStub(running: nil)
        let previous = try await stub.playback.perform(.previous)
        let next = try await stub.playback.perform(.next)
        XCTAssertEqual(previous, .notRunning)
        XCTAssertEqual(next, .notRunning)
        XCTAssertEqual(stub.calls, [.read, .read])
    }

    @MainActor
    func testLaunchFailureDoesNotSend() async {
        let stub = MusicStub(running: nil)
        stub.launchError = .notInstalled
        do {
            _ = try await stub.playback.perform(.play)
            XCTFail("Expected missing app to be reported")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .notInstalled)
        }
        XCTAssertEqual(stub.calls, [.read, .launch])
    }

    @MainActor
    func testAuthorizationFailureIsReportedWithoutRetry() async {
        let stub = MusicStub(running: 88)
        stub.sendError = .notAuthorized
        do {
            _ = try await stub.playback.perform(.play)
            XCTFail("Expected authorization failure to be reported")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .notAuthorized)
        }
        XCTAssertEqual(stub.calls, [.read, .send(.play, 88)])
    }
}

@MainActor
private final class MusicStub {
    enum Call: Equatable {
        case read, launch, send(MusicCommand, Int32)
    }

    private let running: Int32?
    private(set) var calls: [Call] = []
    var launchError: MusicPlaybackError?
    var sendError: MusicPlaybackError?

    init(running: Int32?) { self.running = running }

    var playback: MusicPlayback {
        MusicPlayback(
            runningProcessID: {
                self.calls.append(.read)
                return self.running
            },
            launch: {
                self.calls.append(.launch)
                if let error = self.launchError { throw error }
                return 42
            },
            send: { command, process in
                self.calls.append(.send(command, process))
                if let error = self.sendError { throw error }
                return .playing
            }
        )
    }
}
