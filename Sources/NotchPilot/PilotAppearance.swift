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
    mutating func set(_ color: Color, key: String) {
        guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return }
        func component(_ n: CGFloat) -> Int { Int((min(1, max(0, n)) * 255).rounded()) }
        values[key] = component(ns.redComponent) << 16 | component(ns.greenComponent) << 8 | component(ns.blueComponent)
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
                        ColorPicker(role.title, selection: binding(role.rawValue, fallback: palette.color(role)),
                                    supportsOpacity: false)
                    }
                    Divider()
                    HStack {
                        TextField("Rundennummer", value: $lapNumber, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 75)
                        ColorPicker("Rundenfarbe", selection: binding("lap.\(lapNumber)", fallback: palette.lap(lapNumber)),
                                    supportsOpacity: false)
                            .disabled(!validLap)
                        Button("Standard") {
                            var changed = palette
                            changed.values.removeValue(forKey: "lap.\(lapNumber)")
                            data = changed.encoded
                        }
                        .disabled(!validLap)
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

    private func binding(_ key: String, fallback: Color) -> Binding<Color> {
        Binding(
            get: { palette.values[key].map { PilotPalette.color(rgb: $0) } ?? fallback },
            set: { color in
                var changed = palette
                changed.set(color, key: key)
                data = changed.encoded
            }
        )
    }
}
#endif
