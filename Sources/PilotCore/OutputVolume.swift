import Foundation

public struct OutputVolumeReading: Equatable, Sendable {
    public let device: UInt32
    public let level: Double

    public init?(device: UInt32, level: Double) {
        guard device != 0, level.isFinite, (0...1).contains(level) else { return nil }
        self.device = device
        self.level = level
    }
}

public enum OutputVolumeUpdate: Equatable, Sendable {
    case applied(OutputVolumeReading, previous: OutputVolumeReading)
    case changed(OutputVolumeReading)
    case unavailable
}

/// Uses only the current default output and refuses to overwrite a newer reading.
@MainActor
public struct OutputVolumeAccess {
    private let readCurrent: @MainActor () -> OutputVolumeReading?
    private let writeLevel: @MainActor (UInt32, Double) -> Bool

    public init(readCurrent: @escaping @MainActor () -> OutputVolumeReading?,
                writeLevel: @escaping @MainActor (UInt32, Double) -> Bool) {
        self.readCurrent = readCurrent
        self.writeLevel = writeLevel
    }

    public func read() -> OutputVolumeReading? { readCurrent() }

    public func apply(_ level: Double, from reading: OutputVolumeReading) -> OutputVolumeUpdate {
        guard level.isFinite, (0...1).contains(level), let current = readCurrent() else { return .unavailable }
        // Ignore sub-percentage readback jitter, but never override a new device or a
        // user adjustment made in macOS while this panel was still showing an older value.
        guard current.device == reading.device, abs(current.level - reading.level) < 0.005 else {
            return .changed(current)
        }
        guard writeLevel(reading.device, level), let new = readCurrent() else { return .unavailable }
        return new.device == reading.device ? .applied(new, previous: current) : .changed(new)
    }

    /// Restore the exact prior value only if the device and last applied level still match.
    public func restore(_ previous: OutputVolumeReading, from reading: OutputVolumeReading) -> OutputVolumeUpdate {
        guard let current = readCurrent() else { return .unavailable }
        guard previous.device == reading.device, current == reading else { return .changed(current) }
        guard writeLevel(previous.device, previous.level), let new = readCurrent() else { return .unavailable }
        return new.device == previous.device ? .applied(new, previous: current) : .changed(new)
    }
}
