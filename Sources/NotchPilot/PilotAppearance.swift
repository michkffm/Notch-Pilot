#if os(macOS)
import AppKit
import SwiftUI

enum PilotColorRole: String, CaseIterable, Identifiable {
    case header, surface, timerRing, stopwatchAccent, stopwatchRing, lapBest
    case batteryNormal, batteryPlugged, batteryCharging, batteryFull, batteryLow, batteryCritical
    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .header: "App-Akzent"
        case .surface: "Karten"
        case .timerRing: "Timer-Ring"
        case .stopwatchAccent: "Stoppuhr-Akzent"
        case .stopwatchRing: "Stoppuhr-Ring"
        case .lapBest: "Beste Runde"
        case .batteryNormal: "Akku im Betrieb"
        case .batteryPlugged: "Akku am Netz"
        case .batteryCharging: "Akku beim Laden"
        case .batteryFull: "Akku voll"
        case .batteryLow: "Akku niedrig"
        case .batteryCritical: "Akku kritisch"
        }
    }

    var defaultRGB: Int {
        switch self {
        case .header: 0x16B3BB
        case .surface: 0x7F8794
        case .timerRing, .stopwatchRing: 0xF58B26
        case .stopwatchAccent: 0x6966EA
        case .lapBest, .batteryFull, .batteryCharging: 0x29BA62
        case .batteryNormal, .batteryPlugged: 0x16B3BB
        case .batteryLow: 0xF8D344
        case .batteryCritical: 0xF24652
        }
    }
}

struct PilotPalette: Sendable {
    var values: [String: Int] = [:]

    init(data: Data = Data()) {
        values = (try? JSONDecoder().decode([String: Int].self, from: data)) ?? [:]
    }

    var encoded: Data { (try? JSONEncoder().encode(values)) ?? Data() }

    func color(_ role: PilotColorRole) -> Color {
        Self.color(rgb: values[role.rawValue] ?? role.defaultRGB)
    }

    func lap(_ number: Int) -> Color {
        if let rgb = values["lap.\(number)"] { return Self.color(rgb: rgb) }
        let hues: [Double] = [0.50, 0.73, 0.073, 0.34, 0.60, 0.92]
        let index = max(0, number - 1)
        let hue = index < hues.count ? hues[index]
            : (0.24 + Double(index - hues.count) * 0.381966).truncatingRemainder(dividingBy: 1)
        return Color(hue: hue, saturation: 0.69, brightness: 0.94)
    }

    static func color(rgb: Int) -> Color {
        let number = min(0xFFFFFF, max(0, rgb))
        return Color(red: Double((number >> 16) & 0xFF) / 255,
                     green: Double((number >> 8) & 0xFF) / 255,
                     blue: Double(number & 0xFF) / 255)
    }

    @MainActor
    static func rgb(_ color: Color) -> Int? {
        guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func component(_ n: CGFloat) -> Int { Int((min(1, max(0, n)) * 255).rounded()) }
        return component(ns.redComponent) << 16 | component(ns.greenComponent) << 8 | component(ns.blueComponent)
    }

    @MainActor
    mutating func set(_ color: Color, key: String) {
        guard let value = Self.rgb(color) else { return }
        values[key] = value
    }
}

private struct PilotPaletteKey: EnvironmentKey {
    static let defaultValue = PilotPalette()
}

extension EnvironmentValues {
    var pilotPalette: PilotPalette {
        get { self[PilotPaletteKey.self] }
        set { self[PilotPaletteKey.self] = newValue }
    }
}

struct AppearancePanel: View {
    @Binding var data: Data
    @AppStorage("blinkDialSecond") private var blinkDialSecond = true
    @AppStorage("blinkTimer") private var blinkTimer = false
    @AppStorage("blinkBattery") private var blinkBattery = false
    @State private var lapNumber = 1
    @State private var expandedColor: String?
    let close: () -> Void

    private var palette: PilotPalette { PilotPalette(data: data) }
    private var validLap: Bool { (1...99_999).contains(lapNumber) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Farben & Hinweise", systemImage: "paintpalette")
                    .font(.headline)
                Spacer()
                Button("Fertig", action: close)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(PilotColorRole.allCases) { role in
                        colorEditor(role.title, key: role.rawValue, fallback: palette.color(role))
                    }
                    Divider()
                    HStack {
                        TextField("Rundennummer", value: $lapNumber, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 75)
                        Spacer()
                        Text("Rundennummer")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Standard") {
                            var changed = palette
                            changed.values.removeValue(forKey: "lap.\(lapNumber)")
                            data = changed.encoded
                        }
                        .disabled(!validLap)
                    }
                    if validLap {
                        colorEditor("Rundenfarbe", key: "lap.\(lapNumber)", fallback: palette.lap(lapNumber))
                    }
                    Divider()
                    Toggle("Aktuellen Zeitstrich blinken lassen", isOn: $blinkDialSecond)
                    Toggle("Beim Timerablauf blinken", isOn: $blinkTimer)
                    Toggle("Bei Akkuwechsel blinken", isOn: $blinkBattery)
                    Text("Kurze Hinweise im geöffneten Menü. Bei „Bewegung reduzieren“ bleibt der Hinweis statisch.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Alle Farben zurücksetzen") { data = Data() }
                }
                .padding(.trailing, 4)
            }
            .frame(height: 277)
        }
        .padding(11)
        .pilotCard()
    }

    private func colorEditor(_ title: LocalizedStringKey, key: String, fallback: Color) -> some View {
        InlinePilotColorEditor(
            title: title,
            rgb: Binding(
                get: { min(0xFFFFFF, max(0, palette.values[key] ?? PilotPalette.rgb(fallback) ?? 0)) },
                set: { value in
                    var changed = palette
                    changed.values[key] = min(0xFFFFFF, max(0, value))
                    data = changed.encoded
                }
            ),
            expanded: Binding(
                get: { expandedColor == key },
                set: { expandedColor = $0 ? key : nil }
            )
        )
        .id(key)
    }
}

/// Keep the editor inside the dashboard; the system color panel may not
/// become visible for the menu-bar application's accessory windows.
private struct InlinePilotColorEditor: View {
    let title: LocalizedStringKey
    @Binding var rgb: Int
    @Binding var expanded: Bool
    private let presets = [0xF24652, 0xF58B26, 0xF8D344, 0x29BA62, 0x16B3BB, 0x6966EA, 0xB34BEF, 0xFFFFFF]

    private func hex(_ value: Int) -> String { String(format: "#%06X", value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(title)
                    Spacer(minLength: 4)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(PilotPalette.color(rgb: rgb))
                        .frame(width: 42, height: 17)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.35)))
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(verbatim: hex(rgb)))
            if expanded {
                HStack(spacing: 7) {
                    ForEach(presets, id: \.self) { preset in
                        Button {
                            rgb = preset
                        } label: {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(PilotPalette.color(rgb: preset))
                                .frame(width: 23, height: 23)
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(
                                    rgb == preset ? Color.primary : Color.primary.opacity(0.3),
                                    lineWidth: rgb == preset ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: hex(preset)))
                    }
                }
                channel("Rot", shift: 16)
                channel("Grün", shift: 8)
                channel("Blau", shift: 0)
                Text(verbatim: hex(rgb))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func channel(_ label: LocalizedStringKey, shift: Int) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.caption).frame(width: 40, alignment: .leading)
            Slider(value: Binding(
                get: { Double((rgb >> shift) & 0xFF) },
                set: { value in
                    let part = min(255, max(0, Int(value.rounded())))
                    rgb = (rgb & ~(0xFF << shift)) | (part << shift)
                }
            ), in: 0...255, step: 1) {
                Text(label)
            }
            .labelsHidden()
            .accessibilityLabel(Text(label))
            Text(verbatim: String((rgb >> shift) & 0xFF))
                .font(.caption.monospacedDigit())
                .frame(width: 28, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}
#endif
