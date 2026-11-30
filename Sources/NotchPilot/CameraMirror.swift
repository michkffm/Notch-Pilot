#if os(macOS)
import AppKit
import AVFoundation
import Combine
import Foundation
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
struct CameraMirrorPanel: View {
    @State private var mirror = MirrorController()
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Kameraspiegel", systemImage: "video")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Schließen") { mirror.stop(); close() }
            }
            switch mirror.state {
            case .idle:
                Text("Nur ein Live-Spiegelbild. Kein Mikrofon, keine Aufnahme, keine Übertragung.")
                    .foregroundStyle(.secondary)
                Button("Kamera einschalten") { mirror.start() }
            case .requesting, .starting:
                ProgressView("Kamera wird vorbereitet …")
            case .running:
                MirrorPreview(layer: mirror.previewLayer)
                    .frame(height: 178)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                Button("Kamera ausschalten") { mirror.stop() }
            case .denied:
                Text("Kamerazugriff ist aus. Sie können ihn in den Systemeinstellungen unter Datenschutz & Sicherheit → Kamera erlauben.")
                    .foregroundStyle(.secondary)
                Button("Erneut prüfen") { mirror.stop() }
            case .unavailable:
                Text("Keine eingebaute Kamera gefunden.").foregroundStyle(.secondary)
                Button("Erneut prüfen") { mirror.stop() }
            case .failed:
                Text("Die Kamera konnte nicht gestartet werden.").foregroundStyle(.secondary)
                Button("Erneut prüfen") { mirror.stop() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear { mirror.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            // A system permission dialog can briefly take focus. In that case
            // do not start automatically after the dialog if the panel closes.
            mirror.stop()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in
            mirror.stop()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in
            mirror.stop()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            mirror.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification,
                                                         object: mirror.capture.session).receive(on: RunLoop.main)) { _ in
            mirror.interrupted()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.didStopRunningNotification,
                                                         object: mirror.capture.session).receive(on: RunLoop.main)) { _ in
            mirror.captureEnded()
        }
    }
}

@MainActor
@Observable
private final class MirrorController {
    enum State: Equatable {
        case idle, requesting, starting, running, denied, unavailable, failed
    }

    private(set) var state = State.idle
    private var activeRequest: UUID?
    let capture: MirrorCapture
    let previewLayer: AVCaptureVideoPreviewLayer

    init() {
        let capture = MirrorCapture()
        self.capture = capture
        previewLayer = AVCaptureVideoPreviewLayer(session: capture.session)
        previewLayer.videoGravity = .resizeAspect
    }

    func start() {
        guard state == .idle else { return }
        let request = capture.activation.begin()
        activeRequest = request
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: open(request)
        case .notDetermined:
            state = .requesting
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard capture.activation.isCurrent(request) else { return }
                if granted { open(request) }
                else { finish(.denied) }
            }
        default:
            finish(.denied)
        }
    }

    func stop() {
        // Avoid scheduling an unnecessary stop for a panel that never started.
        guard state != .idle else { return }
        finish(.idle)
    }

    func interrupted() {
        guard state == .starting || state == .running else { return }
        finish(.failed)
    }

    func captureEnded() {
        // A queued intentional stop may be observed while a new attempt is
        // still starting. Do not treat it as an interruption of that attempt.
        guard state == .running, let request = activeRequest else { return }
        Task {
            let running = await capture.isRunning()
            // Ignore stale notifications from a previously stopped session.
            guard !running, state == .running, capture.activation.isCurrent(request) else { return }
            finish(.idle)
        }
    }

    private func finish(_ next: State) {
        capture.stop()
        activeRequest = nil
        state = next
    }

    private func open(_ request: UUID) {
        state = .starting
        Task {
            let outcome = await capture.start(request)
            guard capture.activation.isCurrent(request) else { return }
            switch outcome {
            case .running:
                if let connection = previewLayer.connection, connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = true
                    previewLayer.setAffineTransform(.identity)
                } else {
                    previewLayer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
                }
                state = .running
            case .unavailable: finish(.unavailable)
            case .failed: finish(.failed)
            case .cancelled: finish(.idle)
            }
        }
    }
}

/// Session configuration, hardware startup and teardown all run on one serial
/// queue. Only the AVFoundation preview layer attaches to the immutable session
/// reference on the main actor; there are no recording/data/audio outputs.
private final class MirrorCapture: @unchecked Sendable {
    enum Outcome: Sendable { case running, unavailable, failed, cancelled }
    let activation = MirrorActivation()
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "de.notchpilot.camera-mirror", qos: .userInitiated)

    func start(_ request: UUID) async -> Outcome {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.run(request))
            }
        }
    }

    func isRunning() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.session.isRunning)
            }
        }
    }

    func stop() {
        activation.invalidate()
        queue.async { self.stopAndRemoveInputs() }
    }

    private func run(_ request: UUID) -> Outcome {
        dispatchPrecondition(condition: .onQueue(queue))
        guard activation.isCurrent(request) else { return .cancelled }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) else {
            return .unavailable
        }
        guard let input = try? AVCaptureDeviceInput(device: camera) else { return .failed }
        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        let canAdd = session.canAddInput(input)
        if canAdd { session.addInput(input) }
        session.commitConfiguration()
        guard canAdd else { return .failed }
        guard activation.isCurrent(request) else {
            stopAndRemoveInputs()
            return .cancelled
        }
        session.startRunning()
        guard activation.isCurrent(request) else {
            stopAndRemoveInputs()
            return .cancelled
        }
        return session.isRunning ? .running : .failed
    }

    private func stopAndRemoveInputs() {
        dispatchPrecondition(condition: .onQueue(queue))
        if session.isRunning { session.stopRunning() }
        guard !session.inputs.isEmpty else { return }
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        session.commitConfiguration()
    }
}

private struct MirrorPreview: NSViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let host = NSView(frame: .zero)
        host.wantsLayer = true
        host.layer = layer
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        nsView.layer = nil
    }
}
#endif
