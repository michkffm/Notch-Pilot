import XCTest
@testable import PilotCore

final class MusicPlaybackTests: XCTestCase {
    func testPlayerStateAcceptsNativeEnumeratedDescriptorType() {
        let descriptor = NSAppleEventDescriptor(enumCode: MusicPlayerState.playing.rawValue)
        XCTAssertEqual(MusicPlayerState.enumerationDescriptorType, descriptor.descriptorType)
        XCTAssertEqual(descriptor.enumCodeValue, MusicPlayerState.playing.rawValue)
        XCTAssertNotEqual(MusicPlayerState.enumerationDescriptorType, NSAppleEventDescriptor(int32: 1).descriptorType)
    }

    func testToggleRetriesMissingAndUnrecognizedPostCommandStates() {
        let playing = MusicPlayerState.playing.rawValue
        let paused = MusicPlayerState.paused.rawValue
        var replies: [UInt32?] = [nil, 0, playing, paused]
        var waits = 0
        let code = MusicPlayerState.confirmedToggleState(before: playing,
            read: { replies.removeFirst() }, wait: { waits += 1 })
        XCTAssertEqual(code, paused)
        XCTAssertTrue(replies.isEmpty)
        XCTAssertEqual(waits, 3)
    }

    func testToggleBoundsRetriesWhenAllPostCommandStatesAreMissing() {
        let playing = MusicPlayerState.playing.rawValue
        var reads = 0
        var waits = 0
        let code = MusicPlayerState.confirmedToggleState(before: playing,
            read: { reads += 1; return nil }, wait: { waits += 1 })
        XCTAssertNil(code)
        XCTAssertEqual(reads, 4)
        XCTAssertEqual(waits, 3)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: code), .sent)
    }

    func testToggleConfirmsDelayedPauseWithoutReportingTheOldPlayingState() {
        let playing = MusicPlayerState.playing.rawValue
        let paused = MusicPlayerState.paused.rawValue
        var replies = [playing, playing, paused]
        var waits = 0
        let code = MusicPlayerState.confirmedToggleState(before: playing,
            read: { replies.removeFirst() }, wait: { waits += 1 })
        XCTAssertEqual(code, paused)
        XCTAssertEqual(waits, 2)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: code), .paused)
    }

    func testToggleDoesNotConfirmAnUnchangedOrUnavailableState() {
        let playing = MusicPlayerState.playing.rawValue
        var reads = 0
        var waits = 0
        let code = MusicPlayerState.confirmedToggleState(before: playing,
            read: { reads += 1; return playing }, wait: { waits += 1 })
        XCTAssertNil(code)
        XCTAssertEqual(reads, 4)
        XCTAssertEqual(waits, 3)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: code), .sent)
        XCTAssertNil(MusicPlayerState.confirmedToggleState(before: nil,
            read: { XCTFail("No known starting state"); return playing },
            wait: { XCTFail("No read to retry") }))
    }

    @MainActor
    func testSeparateControlsCannotOverlapPlayerRequestsOrReleaseNewerRequest() throws {
        let menu = MusicRequestGate()
        let dashboard = menu
        let play = try XCTUnwrap(menu.begin())
        XCTAssertTrue(dashboard.isBusy)
        XCTAssertNil(dashboard.begin())
        menu.end(play)
        let volume = try XCTUnwrap(dashboard.begin())
        XCTAssertNotEqual(volume, play)
        menu.end(play)
        XCTAssertTrue(menu.isBusy)
        XCTAssertNil(menu.begin())
        dashboard.end(volume)
        XCTAssertFalse(menu.isBusy)
    }

    func testAppleEventErrorsDistinguishConsentDenialAndTimeout() {
        XCTAssertEqual(MusicPlaybackError(appleEventStatusCode: -1744), .consentRequired)
        XCTAssertEqual(MusicPlaybackError(appleEventStatusCode: -1743), .notAuthorized)
        XCTAssertEqual(MusicPlaybackError(appleEventStatusCode: -1712), .timedOut)
        XCTAssertEqual(MusicPlaybackError(appleEventStatusCode: -1708), .commandFailed)
    }

    func testPlayersUseDifferentAppTargetsAndEventSuites() {
        XCTAssertEqual(MusicSource.appleMusic.bundleIdentifier, "com.apple.Music")
        XCTAssertEqual(MusicSource.spotify.bundleIdentifier, "com.spotify.client")
        XCTAssertNotEqual(MusicSource.appleMusic.eventSuite, MusicSource.spotify.eventSuite)
    }

    func testAppleEventPlayerStatesDistinguishPausedStoppedAndUnrecognized() {
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .play, stateCode: 0x6B505350), .playing)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: 0x6B505370), .paused)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .next, stateCode: 0x6B505353), .stopped)
        XCTAssertNil(MusicPlayerState.outcomeWithoutTrack(for: .play, stateCode: 0x6B505353))
        XCTAssertNil(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: 0x6B505353))
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .previous, stateCode: 0x6B505346), .sent)
        XCTAssertEqual(MusicPlayerState.outcomeWithoutTrack(for: .playPause, stateCode: nil), .sent)
    }

    @MainActor
    func testPlayWithClosedMusicLaunchesBeforeSendingOnce() async throws {
        let stub = MusicStub(running: nil)
        let result = try await stub.playback.perform(.playPause)
        XCTAssertEqual(result, .playing)
        XCTAssertEqual(stub.calls, [.read, .launch, .ready(42), .read, .send(.play, 42), .read])
    }

    @MainActor
    func testToggleAndSkipsUseRunningProcessWithoutLaunching() async throws {
        let stub = MusicStub(running: 88)
        for command in [MusicCommand.playPause, .next, .previous] {
            _ = try await stub.playback.perform(command)
        }
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.playPause, 88), .read,
                                    .read, .ready(88), .read, .send(.next, 88), .read,
                                    .read, .ready(88), .read, .send(.previous, 88), .read])
    }

    @MainActor
    func testUnconfirmedPlaybackStaysUnconfirmedWithoutSendingAgain() async throws {
        let stub = MusicStub(running: 88)
        stub.sendOutcome = .sent
        let outcome = try await stub.playback.perform(.next)
        XCTAssertEqual(outcome, .sent)
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.next, 88), .read])
    }

    @MainActor
    func testPlayerThatExitsOrChangesDuringReadinessReceivesNoCommand() async throws {
        for initial in [nil, Int32(88)] {
            for replacement in [nil, Int32(99)] {
                let stub = MusicStub(running: initial)
                stub.onReady = { stub.running = replacement }
                defer { stub.onReady = nil }

                let result = try await stub.playback.perform(.playPause)

                XCTAssertEqual(result, .notRunning)
                XCTAssertEqual(stub.calls, initial == nil
                    ? [.read, .launch, .ready(42), .read]
                    : [.read, .ready(88), .read])
            }
        }
    }

    @MainActor
    func testReadinessTimeoutFromExitedOrRestartedPlayerIsDiscarded() async throws {
        for initial in [nil, Int32(88)] {
            for replacement in [nil, Int32(99)] {
                let stub = MusicStub(running: initial)
                stub.onReady = { stub.running = replacement }
                defer { stub.onReady = nil }
                stub.readinessError = .startupTimedOut

                let result = try await stub.playback.perform(.playPause)

                XCTAssertEqual(result, .notRunning)
                XCTAssertEqual(stub.calls, initial == nil
                    ? [.read, .launch, .ready(42), .read]
                    : [.read, .ready(88), .read])
            }
        }
    }

    @MainActor
    func testCancellationStillWinsOverReadinessTimeout() async {
        let stub = MusicStub(running: 88)
        stub.readinessError = .startupTimedOut
        stub.onReady = { withUnsafeCurrentTask { $0?.cancel() } }
        defer { stub.onReady = nil }

        let task = Task { @MainActor in
            try await stub.playback.perform(.playPause)
        }
        do {
            _ = try await task.value
            XCTFail("Expected cancellation rather than the late readiness error")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(stub.calls, [.read, .ready(88)])
    }

    @MainActor
    func testReplyFromExitedOrRestartedPlayerDoesNotReportPlaying() async throws {
        for replacement in [nil, Int32(99)] {
            let stub = MusicStub(running: 88)
            stub.onSend = { stub.running = replacement }
            defer { stub.onSend = nil }
            let result = try await stub.playback.perform(.playPause)
            XCTAssertEqual(result, .notRunning)
            XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.playPause, 88), .read])
        }
    }

    @MainActor
    func testFailedReplyFromExitedOrRestartedPlayerDoesNotReportError() async throws {
        for failure in [MusicPlaybackError.timedOut, .notAuthorized] {
            for replacement in [nil, Int32(99)] {
                let stub = MusicStub(running: 88)
                stub.onSend = { stub.running = replacement }
                defer { stub.onSend = nil }
                stub.sendError = failure

                let result = try await stub.playback.perform(.playPause)

                XCTAssertEqual(result, .notRunning)
                XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.playPause, 88), .read])
            }
        }
    }

    @MainActor
    func testCancellationStillWinsOverFailedReply() async {
        let stub = MusicStub(running: 88)
        stub.sendError = .timedOut
        stub.onSend = {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        let task = Task { @MainActor in
            try await stub.playback.perform(.playPause)
        }
        do {
            _ = try await task.value
            XCTFail("Expected cancellation rather than the late playback error")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.playPause, 88)])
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
    func testAlreadyCancelledPlaybackDoesNotTouchEitherPlayer() async {
        for running in [nil, Int32(42)] {
            let stub = MusicStub(running: running)
            let task = Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                return try await stub.playback.perform(.playPause)
            }
            do {
                _ = try await task.value
                XCTFail("Expected cancellation")
            } catch {
                XCTAssertTrue(error is CancellationError)
            }
            XCTAssertEqual(stub.calls, [])
        }
    }

    @MainActor
    func testInvalidProcessIdentifiersCannotReceivePlaybackEvents() async {
        let running = MusicStub(running: 0)
        let launching = MusicStub(running: nil)
        launching.launchedPID = -1
        for (stub, expected) in [(running, MusicPlaybackError.commandFailed), (launching, .launchFailed)] {
            do {
                _ = try await stub.playback.perform(.playPause)
                XCTFail("Expected invalid process identifier to be rejected")
            } catch {
                XCTAssertEqual(error as? MusicPlaybackError, expected)
            }
        }
        XCTAssertEqual(running.calls, [.read])
        XCTAssertEqual(launching.calls, [.read, .launch])
    }

    @MainActor
    func testDisappearingPlayerDoesNotReceivePlaybackDuringStartup() async throws {
        let stub = MusicStub(running: nil)
        stub.ready = false
        let result = try await stub.playback.perform(.playPause)
        XCTAssertEqual(result, .notRunning)
        XCTAssertEqual(stub.calls, [.read, .launch, .ready(42)])
    }

    @MainActor
    func testStartupTimeoutDoesNotRetryOrSendPlayback() async throws {
        let stub = MusicStub(running: 88)
        stub.readinessError = .startupTimedOut
        do {
            _ = try await stub.playback.perform(.playPause)
            XCTFail("Expected startup timeout")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .startupTimedOut)
        }
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read])
    }

    @MainActor
    func testUnansweredPlaybackCommandIsNotReportedAsStartupTimeout() async {
        let stub = MusicStub(running: 88)
        stub.sendError = .timedOut
        do {
            _ = try await stub.playback.perform(.playPause)
            XCTFail("Expected command reply timeout")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .timedOut)
        }
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.playPause, 88), .read])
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
        XCTAssertEqual(stub.calls, [.read, .ready(88), .read, .send(.play, 88), .read])
    }
}

@MainActor
private final class MusicStub {
    enum Call: Equatable {
        case read, launch, ready(Int32), send(MusicCommand, Int32)
    }

    var running: Int32?
    private(set) var calls: [Call] = []
    var launchError: MusicPlaybackError?
    var ready = true
    var readinessError: MusicPlaybackError?
    var launchedPID: Int32 = 42
    var sendError: MusicPlaybackError?
    var sendOutcome: MusicOutcome = .playing
    var onReady: (() -> Void)?
    var onSend: (() -> Void)?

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
                self.running = self.launchedPID
                return self.launchedPID
            },
            waitUntilReady: { process in
                self.calls.append(.ready(process))
                self.onReady?()
                if let error = self.readinessError { throw error }
                return self.ready
            },
            send: { command, process in
                self.calls.append(.send(command, process))
                self.onSend?()
                if let error = self.sendError { throw error }
                return self.sendOutcome
            }
        )
    }
}

final class MusicVolumeTests: XCTestCase {
    @MainActor
    func testClosedAndRelaunchedPlayerNeverReceiveAWrite() async throws {
        let stub = VolumeStub()
        let access = stub.access
        let closed = try await access.read()
        XCTAssertNil(closed)
        XCTAssertTrue(stub.operations.isEmpty)

        stub.pid = 12
        let available = try await access.read()
        let reading = try XCTUnwrap(available)
        XCTAssertEqual(reading.level, 38)
        stub.pid = 13
        let stale = try await access.set(0, using: reading)
        XCTAssertEqual(stale, .unavailable)
        XCTAssertEqual(stub.operations, [.read(12)])
    }

    @MainActor
    func testSetReportsVerifiedReadBackForSameProcess() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        let reading = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        let applied = try await stub.access.set(25, using: reading)
        XCTAssertEqual(applied, .applied(MusicVolumeReading(processID: 12, level: 27)!))
        XCTAssertEqual(stub.operations, [.read(12), .write(12, 25)])
    }

    @MainActor
    func testConfirmedVolumeAlreadyAtRequestedLevelDoesNotSendAWrite() async throws {
        for level in [0, 38, 100] {
            let stub = VolumeStub()
            stub.pid = 12
            stub.nextRead = level
            let reading = try XCTUnwrap(MusicVolumeReading(processID: 12, level: level))
            let result = try await stub.access.set(level, using: reading)
            XCTAssertEqual(result, .applied(reading))
            XCTAssertEqual(stub.operations, [.read(12)])
        }
    }

    @MainActor
    func testExternalVolumeChangeOnSamePlayerPreventsWrite() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        stub.nextRead = 72
        let stale = MusicVolumeReading(processID: 12, level: 38)!
        let result = try await stub.access.set(25, using: stale)
        XCTAssertEqual(result, .changed(MusicVolumeReading(processID: 12, level: 72)!))
        XCTAssertEqual(stub.operations, [.read(12)])
    }

    @MainActor
    func testPlayerExitDuringPreflightPreventsWrite() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        stub.exitsDuringRead = true
        let stale = MusicVolumeReading(processID: 12, level: 38)!
        let result = try await stub.access.set(25, using: stale)
        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(stub.operations, [.read(12)])
    }

    @MainActor
    func testResponseFromPlayerThatQuitDuringReadIsDiscarded() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        stub.exitsDuringRead = true
        let result = try await stub.access.read()
        XCTAssertNil(result)
        XCTAssertEqual(stub.operations, [.read(12)])
    }

    @MainActor
    func testFailedVolumeReadFromExitedPlayerCannotBeShownOrTriggerWrite() async throws {
        for settingVolume in [false, true] {
            let stub = VolumeStub()
            stub.pid = 12
            stub.exitsDuringRead = true
            stub.readError = .notAuthorized
            let reading = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
            if settingVolume {
                let value = try await stub.access.set(25, using: reading)
                XCTAssertEqual(value, .unavailable)
            } else {
                let value = try await stub.access.read()
                XCTAssertNil(value)
            }
            XCTAssertEqual(stub.operations, [.read(12)])
        }
    }

    @MainActor
    func testFailedVolumeWriteAfterRestartIsDiscardedWithoutRetry() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        stub.restartsDuringWrite = true
        stub.writeError = .timedOut
        let reading = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        let value = try await stub.access.set(25, using: reading)
        XCTAssertEqual(value, .unavailable)
        XCTAssertEqual(stub.operations, [.read(12), .write(12, 25)])
    }

    @MainActor
    func testFailureFromCurrentVolumePlayerStillSurfaces() async {
        let stub = VolumeStub()
        stub.pid = 12
        stub.readError = .notAuthorized
        do {
            _ = try await stub.access.read()
            XCTFail("Expected permission error from current player")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .notAuthorized)
        }
        XCTAssertEqual(stub.operations, [.read(12)])
    }

    @MainActor
    func testInvalidLevelAndReadBackFailClosed() async throws {
        let stub = VolumeStub()
        stub.pid = 12
        let reading = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        do {
            _ = try await stub.access.set(101, using: reading)
            XCTFail("Invalid input must not be sent")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .commandFailed)
        }
        XCTAssertTrue(stub.operations.isEmpty)

        stub.nextRead = -1
        do {
            _ = try await stub.access.read()
            XCTFail("An out-of-range player response must not be displayed")
        } catch {
            XCTAssertEqual(error as? MusicPlaybackError, .commandFailed)
        }
    }
}

@MainActor
private final class VolumeStub {
    enum Operation: Equatable { case read(Int32), write(Int32, Int) }

    var pid: Int32?
    var nextRead = 38
    var exitsDuringRead = false
    var restartsDuringWrite = false
    var readError: MusicPlaybackError?
    var writeError: MusicPlaybackError?
    private(set) var operations: [Operation] = []

    var access: MusicVolumeAccess {
        MusicVolumeAccess(
            runningProcessID: { self.pid },
            readLevel: { pid in
                self.operations.append(.read(pid))
                if self.exitsDuringRead { self.pid = nil }
                if let failure = self.readError { throw failure }
                return self.nextRead
            },
            writeLevel: { pid, level in
                self.operations.append(.write(pid, level))
                if self.restartsDuringWrite { self.pid = pid + 1 }
                if let failure = self.writeError { throw failure }
                return 27
            }
        )
    }
}

final class MusicMuteMemoryTests: XCTestCase {
    func testRestoreIsConsumerSpecificAndRequiresAConfirmedMute() throws {
        let audible = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        let muted = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 0))
        var memory = MusicMuteMemory()
        memory.observe(muted, for: .appleMusic)
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: muted))
        memory.observe(muted, for: .appleMusic, mutedFrom: audible)
        memory.observe(muted, for: .appleMusic)
        XCTAssertEqual(memory.restoreLevel(for: .appleMusic, current: muted), 38)
        XCTAssertNil(memory.restoreLevel(for: .spotify, current: muted))
        memory.invalidate(.appleMusic)
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: muted))
    }

    func testPositiveReadingClearsOldRestoreBeforeAnotherExternalMute() throws {
        let audible = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        let manuallyAdjusted = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 17))
        let muted = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 0))
        var memory = MusicMuteMemory()
        memory.observe(muted, for: .appleMusic, mutedFrom: audible)
        memory.observe(manuallyAdjusted, for: .appleMusic)
        memory.observe(muted, for: .appleMusic)
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: muted))
    }

    func testDifferentProcessNeverInheritsOldVolume() throws {
        let audible = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 38))
        let muted = try XCTUnwrap(MusicVolumeReading(processID: 12, level: 0))
        let newMuted = try XCTUnwrap(MusicVolumeReading(processID: 13, level: 0))
        var memory = MusicMuteMemory()
        memory.observe(muted, for: .appleMusic, mutedFrom: audible)
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: newMuted))
        memory.observe(newMuted, for: .appleMusic, mutedFrom: audible)
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: newMuted))
        XCTAssertNil(memory.restoreLevel(for: .appleMusic, current: muted))
    }
}
