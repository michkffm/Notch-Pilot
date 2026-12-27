#if os(macOS)
import AudioToolbox
import CoreAudio
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
private enum MacOutputVolume {
    static let access = OutputVolumeAccess(readCurrent: read, writeLevel: write)

    private static func defaultOutput() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var result = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &result)
        return status == noErr && result != kAudioObjectUnknown ? result : nil
    }

    private static func levelProperty() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                   mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read() -> OutputVolumeReading? {
        guard let device = defaultOutput() else { return nil }
        var property = levelProperty()
        guard AudioObjectHasProperty(device, &property) else { return nil }
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &property, &settable) == noErr, settable.boolValue else { return nil }
        var level = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &level) == noErr,
              defaultOutput() == device else { return nil }
        return OutputVolumeReading(device: device, level: Double(level))
    }

    private static func write(device: UInt32, level: Double) -> Bool {
        guard device == defaultOutput() else { return false }
        var property = levelProperty()
        var value = Float32(level)
        return AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }
}

@MainActor
struct SystemVolumePanel: View {
    let close: () -> Void
    @State private var reading: OutputVolumeReading?
    @State private var draft: Double = 0
    @State private var changed = false
    @State private var previous: OutputVolumeReading?
    @State private var restoreIncomplete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("Systemlautstärke", systemImage: "speaker.wave.2")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Schließen", action: close)
            }
            if let reading {
                HStack {
                    Slider(value: $draft, in: 0...1, step: 0.01) { Text("Systemlautstärke") }
                        .labelsHidden()
                        .accessibilityValue(Text(draft, format: .percent.precision(.fractionLength(0))))
                    Text(draft, format: .percent.precision(.fractionLength(0)))
                        .font(.caption.monospacedDigit()).frame(minWidth: 35)
                    Button("Anwenden") {
                        switch MacOutputVolume.access.apply(draft, from: reading) {
                        case let .applied(value, previous: original):
                            previous = original
                            restoreIncomplete = false
                            self.reading = value
                            draft = value.level
                            changed = false
                        case let .changed(value):
                            previous = nil
                            restoreIncomplete = false
                            self.reading = value
                            draft = value.level
                            changed = true
                        case .unavailable:
                            previous = nil
                            restoreIncomplete = false
                            self.reading = nil
                            changed = false
                        }
                    }
                    .disabled(abs(reading.level - draft) < 0.005)
                }
                if let previous {
                    Button("Vorherige Lautstärke wiederherstellen") {
                        self.previous = nil
                        switch MacOutputVolume.access.restore(previous, from: reading) {
                        case let .applied(value, previous: _):
                            self.reading = value
                            draft = value.level
                            changed = false
                            restoreIncomplete = value != previous
                        case let .changed(value):
                            self.reading = value
                            draft = value.level
                            changed = true
                            restoreIncomplete = false
                        case .unavailable:
                            self.reading = nil
                            changed = false
                            restoreIncomplete = false
                        }
                    }
                    .controlSize(.small)
                }
                if restoreIncomplete {
                    Text("Die vorherige Lautstärke konnte nicht exakt wiederhergestellt werden.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if changed {
                    Text("Ausgabe oder Lautstärke geändert. Bitte wählen Sie den Pegel erneut.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Die Lautstärke dieses Ausgabegeräts lässt sich hier nicht regeln.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Erneut prüfen") { refresh() }
                .controlSize(.small)
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        changed = false
        restoreIncomplete = false
        let latest = MacOutputVolume.access.read()
        if latest != reading { previous = nil }
        reading = latest
        if let reading { draft = reading.level }
    }
}
#endif
