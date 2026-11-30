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

/// Uses only the current default output; rejects a selection made for a different device.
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

    public func apply(_ level: Double, from reading: OutputVolumeReading) -> OutputVolumeReading? {
        guard level.isFinite, (0...1).contains(level),
              readCurrent()?.device == reading.device,
              writeLevel(reading.device, level),
              let new = readCurrent(), new.device == reading.device else { return nil }
        return new
    }
}
