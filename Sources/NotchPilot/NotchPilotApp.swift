import Foundation
#if SWIFT_PACKAGE
import PilotCore
#endif
#if os(macOS)
import AppKit
import Observation
import SwiftUI

private enum PilotWindow {
    static let dashboard = "pilot.dashboard"
}

/// Provide the timer independently from the status item's visibility and scene environment.
@MainActor
private final class PilotReopenDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var fallbackWindow: NSWindow?
    private var nativeStatusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // On current macOS, use the direct AppKit item verified on a notched Mac.
        // Keep the original MenuBarExtra on macOS 14.
        if #available(macOS 15, *) {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.target = self
            item.button?.action = #selector(openNativeDashboard(_:))
            nativeStatusItem = item
            refreshNativeStatusItem()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let item = nativeStatusItem {
            nativeStatusItem = nil
            NSStatusBar.system.removeStatusItem(item)
        }
    }

    @objc private func openNativeDashboard(_ sender: Any?) {
        showFallbackDashboard()
    }

    private func refreshNativeStatusItem() {
        guard let button = nativeStatusItem?.button else { return }
        let time = PilotTimeModel.shared
        // Reobserve on model changes; its existing clock updates once per second
        // only while running, so the status item needs no separate polling loop.
        withObservationTracking {
            let label: String
            let detail: String
            if let remaining = time.menuBarRemainingSeconds {
                let text = TimingDisplay.clockText(.seconds(remaining))
                label = "NP " + text
                detail = String(localized: "Notch-Pilot: Timer läuft") + " " + text
            } else if time.timerPaused {
                let text = TimingDisplay.clockText(time.timerRemaining, roundUp: true)
                label = "NP " + text
                detail = String(localized: "Notch-Pilot: Timer pausiert") + " " + text
            } else if time.timerFinished {
                label = "NP ✓"
                detail = String(localized: "Notch-Pilot: Timer abgelaufen")
            } else {
                label = "NP"
                detail = "Notch-Pilot"
            }
            button.title = label
            button.toolTip = detail
            button.setAccessibilityLabel(detail)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshNativeStatusItem()
            }
        }
    }

    private var fallbackShelfWindow: NSWindow?
    private var fallbackDashboardWindow: NSWindow?
    #if canImport(Translation)
    private var fallbackTranslationWindow: NSWindow?
    #endif

    private func showFallbackDashboard() {
        let window: NSWindow
        if let existing = fallbackDashboardWindow {
            window = existing
        } else {
            let view = PilotFallbackDashboard(time: .shared) { [weak self] in
                self?.showFallbackTranslation()
            }
            window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Notch-Pilot"
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.center()
            fallbackDashboardWindow = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func showFallbackTranslation() {
        #if canImport(Translation)
        if #available(macOS 15, *) {
            let window: NSWindow
            if let existing = fallbackTranslationWindow {
                window = existing
            } else {
                let view = PilotFallbackTranslation()
                window = NSWindow(contentViewController: NSHostingController(rootView: view))
                window.title = String(localized: "Schnellübersetzung")
                window.isReleasedWhenClosed = false
                window.delegate = self
                window.isRestorable = false
                window.center()
                fallbackTranslationWindow = window
            }
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }
        #endif
    }

    func windowWillClose(_ notification: Notification) {
        #if canImport(Translation)
        // AppKit keeps a non-released window's hosting controller alive after
        // close, so SwiftUI onDisappear alone cannot discard private text.
        // Destroy only the closed translation view. The language pair lives
        // in AppStorage and is restored in a fresh panel on the next open.
        if let window = notification.object as? NSWindow,
           window === fallbackTranslationWindow {
            fallbackTranslationWindow = nil
            window.contentViewController = nil
        }
        #endif
    }

    private func showFallbackShelf() {
        let window: NSWindow
        if let existing = fallbackShelfWindow {
            window = existing
        } else {
            window = NSWindow(contentViewController: NSHostingController(rootView: PilotFallbackShelf()))
            window.title = String(localized: "Dateiablage")
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.center()
            fallbackShelfWindow = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard sender.isRunning else { return true }
        // The passive overlay alone must not prevent reopening the control window.
        if hasVisibleWindows && sender.windows.contains(where: {
            $0.isVisible && !CompactNotchPreview.shared.owns($0)
        }) { return true }
        let window: NSWindow
        if let existing = fallbackWindow {
            window = existing
        } else {
            let view = PilotFallbackTimer(time: .shared, openShelf: { [weak self] in
                self?.showFallbackShelf()
            }, openDashboard: { [weak self] in
                self?.showFallbackDashboard()
            })
            window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Notch-Pilot Timer"
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.center()
            fallbackWindow = window
        }
        sender.activate()
        window.makeKeyAndOrderFront(nil)
        return false
    }
}

private struct PilotFallbackTimer: View {
    let time: PilotTimeModel
    let openShelf: () -> Void
    let openDashboard: () -> Void
    @AppStorage("pilotLanguage") private var language = "de"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("lastTimerSeconds") private var lastTimerSeconds = 300
    @State private var notchPreviewUnavailable = false

    private var scheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Timer").font(.headline)
            let remaining = time.timerStatus == .idle ? Duration.seconds(lastTimerSeconds)
                : (time.menuBarRemainingSeconds.map { Duration.seconds($0) } ?? time.timerRemaining)
            Text(TimingDisplay.clockText(remaining, roundUp: true))
                .font(.system(size: 44, weight: .semibold, design: .monospaced))
                .accessibilityLabel(time.timerStatus == .idle ? Text("Bereit") : Text("Restzeit"))
                .accessibilityValue(TimingDisplay.clockText(remaining, roundUp: true))
            HStack {
                if time.canStartNewTimer {
                    ForEach([1, 5, 15, 25], id: \.self) { preset in
                        Button("\(preset) min") {
                            if time.startTimer(minutes: preset) { lastTimerSeconds = preset * 60 }
                        }
                    }
                } else {
                    if time.timerPaused {
                        Button("Fortsetzen") { _ = time.resumeTimer() }
                    } else {
                        Button("Pause") { _ = time.pauseTimer() }
                    }
                    Button("Abbrechen") { _ = time.cancelTimer() }
                }
            }
            if NotchGeometry.supportsLiveCountdown(time.timerStatus) {
                Button("Timer an der Notch anzeigen") {
                    notchPreviewUnavailable = !CompactNotchPreview.shared.show(
                        time: time, locale: Locale(identifier: language), live: true)
                }
                Button("Notch-Anzeige ausblenden") {
                    CompactNotchPreview.shared.hide()
                    notchPreviewUnavailable = false
                }
            }
            if notchPreviewUnavailable {
                Text("Auf dem Hauptbildschirm steht keine Notch-Vorschau zur Verfügung.")
                    .font(.caption)
            }
            Button("Dateiablage", systemImage: "tray", action: openShelf)
            Button("Dashboard als Fenster öffnen", systemImage: "macwindow", action: openDashboard)
        }
        .padding(24)
        .frame(minWidth: 330)
        .environment(\.locale, Locale(identifier: language))
        .preferredColorScheme(scheme)
    }
}

/// The same complete dashboard, with an explicit translation opener because
/// an AppKit-hosted view does not own the SwiftUI Window scene environment.
private struct PilotFallbackDashboard: View {
    let time: PilotTimeModel
    let openTranslation: () -> Void
    @AppStorage("pilotLanguage") private var language = "de"

    var body: some View {
        PilotPanel(time: time, inDashboardWindow: true, fallbackOpenTranslation: openTranslation)
            .environment(\.locale, Locale(identifier: language))
    }
}

#if canImport(Translation)
@available(macOS 15, *)
private struct PilotFallbackTranslation: View {
    @AppStorage("pilotLanguage") private var language = "de"

    var body: some View {
        QuickTranslationPanel()
            .environment(\.locale, Locale(identifier: language))
    }
}
#endif

private struct PilotFallbackShelf: View {
    @AppStorage("pilotLanguage") private var language = "de"
    @AppStorage("appearance") private var appearance = "system"

    var body: some View {
        FileShelfPanel(standalone: true, close: {})
            .padding(14)
            .frame(minWidth: 330)
            .environment(\.locale, Locale(identifier: language))
            .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
    }
}

@main struct NotchPilotApp: App {
    @NSApplicationDelegateAdaptor(PilotReopenDelegate.self) private var reopenDelegate
    @AppStorage("pilotLanguage") private var language = "de"
    private let launchDestination = LaunchDestination(arguments: ProcessInfo.processInfo.arguments.dropFirst())

    private var usesSwiftUIStatusItem: Bool {
        if #available(macOS 15, *) { return false }
        return true
    }

    var body: some Scene {
        let time = PilotTimeModel.shared
        MenuBarExtra(isInserted: .constant(usesSwiftUIStatusItem)) {
            PilotPanel(time: time)
                .environment(\.locale, Locale(identifier: language))
        } label: {
            TimerMenuLabel(time: time)
                .environment(\.locale, Locale(identifier: language))
        }
        .menuBarExtraStyle(.window)
        if #available(macOS 15, *) {
            Window("Notch-Pilot", id: PilotWindow.dashboard) {
                PilotPanel(time: time, inDashboardWindow: true)
                    .environment(\.locale, Locale(identifier: language))
            }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(launchDestination == .dashboard ? .presented : .suppressed)
            .restorationBehavior(.disabled)

            Window("Dateiablage", id: "pilot.file-shelf") {
                FileShelfPanel(standalone: true, close: {})
                    .padding(14)
                    .frame(minWidth: 330)
                    .environment(\.locale, Locale(identifier: language))
            }
            // Keep the normal menu-bar launch windowless.
            .defaultLaunchBehavior(launchDestination == .fileShelf ? .presented : .suppressed)
            .restorationBehavior(.disabled)
        }
        #if canImport(Translation)
        if #available(macOS 15, *) {
            Window("Schnellübersetzung", id: "pilot.quick-translation") {
                QuickTranslationPanel()
                    .environment(\.locale, Locale(identifier: language))
            }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        }
        #endif
    }
}

private struct TimerMenuLabel: View {
    let time: PilotTimeModel

    var body: some View {
        if let remaining = time.menuBarRemainingSeconds {
            let text = TimingDisplay.clockText(.seconds(remaining))
            Label(text, systemImage: "timer")
                .monospacedDigit()
                .accessibilityLabel("Notch-Pilot: Timer läuft")
                .accessibilityValue(text)
        } else if time.timerPaused {
            Label(TimingDisplay.clockText(time.timerRemaining, roundUp: true), systemImage: "pause.circle")
                .monospacedDigit()
                .accessibilityLabel("Notch-Pilot: Timer pausiert")
                .accessibilityValue(TimingDisplay.clockText(time.timerRemaining, roundUp: true))
        } else if time.timerFinished {
            Image(systemName: "checkmark.circle")
                .accessibilityLabel("Notch-Pilot: Timer abgelaufen")
        } else {
            Image(systemName: "timer")
                .accessibilityLabel("Notch-Pilot")
        }
    }
}

/// A passive preview or optional live countdown. Only shown by explicit user action.
@MainActor
private final class CompactNotchPreview: NSObject {
    static let shared = CompactNotchPreview()
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?
    private weak var liveTimeModel: PilotTimeModel?

    func owns(_ window: NSWindow) -> Bool { panel === window }

    func show(time: PilotTimeModel, locale: Locale, live: Bool = false) -> Bool {
        guard !live || NotchGeometry.supportsLiveCountdown(time.timerStatus) else { return false }
        hide()
        // Do not reach onto another screen when the primary display has no housing.
        guard let screen = NSScreen.screens.first,
              let housing = NotchGeometry.housing(screen: screen.frame, topInset: screen.safeAreaInsets.top,
                                                   topLeft: screen.auxiliaryTopLeftArea,
                                                   topRight: screen.auxiliaryTopRightArea),
              let frame = NotchGeometry.compactPreviewFrame(housing: housing, visibleFrame: screen.visibleFrame)
        else { return false }

        let preview = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        preview.isOpaque = false
        preview.backgroundColor = .clear
        preview.hasShadow = true
        preview.ignoresMouseEvents = true
        if live { preview.hidesOnDeactivate = false }
        preview.level = .floating
        preview.collectionBehavior = [.transient, .ignoresCycle]
        preview.animationBehavior = .none
        preview.contentView = NSHostingView(rootView:
            CompactNotchTimerStatus(time: time)
                .environment(\.locale, locale)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(width: frame.width, height: frame.height)
                .background(.black, in: RoundedRectangle(cornerRadius: 13))
        )
        preview.setFrame(frame, display: false)
        panel = preview
        if live {
            liveTimeModel = time
            time.onTimerSessionEnded = { [weak self, weak preview] in
                guard let self, let preview, self.owns(preview) else { return }
                self.hide()
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(displayContextChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayContextChanged(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        preview.orderFrontRegardless()
        if !live {
            dismissal = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(6)) } catch { return }
                self?.hide()
            }
        }
        return true
    }

    @objc private func displayContextChanged(_ notification: Notification) {
        hide()
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        liveTimeModel?.onTimerSessionEnded = nil
        liveTimeModel = nil
        guard let panel else { return }
        self.panel = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.removeObserver(self, name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        panel.orderOut(nil)
    }
}

private struct CompactNotchTimerStatus: View {
    let time: PilotTimeModel

    private var symbol: String {
        switch time.timerStatus {
        case .idle, .running: "timer"
        case .paused: "pause.circle"
        case .finished: "checkmark.circle"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            if time.timerStatus == .idle {
                Text(verbatim: "Notch-Pilot")
            } else {
                Text("Timer")
                switch time.timerStatus {
                case .idle: EmptyView()
                case .running:
                    let remaining = time.menuBarRemainingSeconds.map { Duration.seconds($0) } ?? time.timerRemaining
                    Text(TimingDisplay.clockText(remaining, roundUp: true)).monospacedDigit()
                case .paused:
                    Text(TimingDisplay.clockText(time.timerRemaining, roundUp: true)).monospacedDigit()
                case .finished: Text("Fertig")
                }
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

struct PilotPanel: View {
    private enum Page: String, CaseIterable, Identifiable {
        case timer, stopwatch, clipboard, hiit, tabata
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .timer: "Timer"
            case .stopwatch: "Stoppuhr"
            case .clipboard: "Verlauf"
            case .hiit: "HIIT"
            case .tabata: "Tabata"
            }
        }
    }
    @AppStorage("pilotPalette") private var paletteData = Data()
    @AppStorage("blinkTimer") private var blinkTimer = false
    @AppStorage("blinkBattery") private var blinkBattery = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @State private var editingAppearance = false
    @State private var editingAudio = false
    @State private var showingSystemVolume = false
    @State private var showingAgenda = false
    @State private var showingFileShelf = false
    @AppStorage("pilotFileShelfPinned") private var shelfPinned = false
    @State private var screenshotUnavailable = false
    @State private var notchPreviewUnavailable = false
    @State private var openingScreenshot = false
    @AppStorage("blinkDialSecond") private var blinkDialSecond = true
    private var animateTicks: Bool { blinkDialSecond && !reduceMotion }
    @State private var lastExport: Bool?
    @State private var pulse = 0
    @State private var glow = false
    @State private var lastPulse: ContinuousClock.Instant?
    @State private var powerPulse = false
    private var palette: PilotPalette { PilotPalette(data: paletteData) }
    private var timerAccent: Color { palette.color(.header) }
    private var stopwatchAccent: Color { palette.color(.stopwatchAccent) }

    private var batteryState: BatteryPowerMode? { battery?.mode }

    private static let authorAvatar: NSImage? = {
        #if SWIFT_PACKAGE
        let resources = Bundle.module
        #else
        let resources = Bundle.main
        #endif
        guard let url = resources.url(forResource: "AuthorAvatar", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 16, height: 16)
        image.isTemplate = false
        return image
    }()

    @AppStorage("pilotLanguage") private var language = "de"
    @Environment(\.locale) private var locale
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("lastTimerSeconds") private var lastTimerSeconds = 300
    @State private var page = Page.timer
    @State private var batteryPanelID = UUID()
    private let batteryMonitor = BatteryMonitor.shared
    private var battery: BatterySnapshot? { batteryMonitor.snapshot }
    @State private var customTime = false
    @State private var minutes = ""
    @State private var seconds = ""
    let time: PilotTimeModel

    private let inDashboardWindow: Bool
    private let fallbackOpenTranslation: (() -> Void)?

    init(time: PilotTimeModel, inDashboardWindow: Bool = false,
         fallbackOpenTranslation: (() -> Void)? = nil) {
        self.time = time
        self.inDashboardWindow = inDashboardWindow
        self.fallbackOpenTranslation = fallbackOpenTranslation
    }

    private var scheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }

    private var timerActive: Bool { time.timerDeadline != nil || time.timerPaused }
    private var customDuration: Int? {
        guard let m = Int(minutes.isEmpty ? "0" : minutes), (0...1_440).contains(m),
              let s = Int(seconds.isEmpty ? "0" : seconds), (0...59).contains(s),
              TimeControls.allowedSeconds.contains(m * 60 + s) else { return nil }
        return m * 60 + s
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if notchPreviewUnavailable {
                Text("Auf dem Hauptbildschirm steht keine Notch-Vorschau zur Verfügung.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if showingSystemVolume {
                SystemVolumePanel { showingSystemVolume = false }
            } else if showingAgenda {
                AgendaPanel { showingAgenda = false }
            } else if showingFileShelf {
                FileShelfPanel { showingFileShelf = false }
            } else if editingAppearance {
                AppearancePanel(data: $paletteData) { editingAppearance = false }
            } else if editingAudio {
                AudioSettingsPanel(time: time) { editingAudio = false }
            } else {
                dashboard
            }
        }
        .padding(14)
        .frame(width: 364)
        .environment(\.pilotPalette, palette)
        .preferredColorScheme(scheme)
        .alert("Bildschirmfoto konnte nicht geöffnet werden", isPresented: $screenshotUnavailable) {
            Button("Schließen", role: .cancel) {}
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(palette.color(powerPulse ? .batteryCharging : .timerRing).opacity(glow ? 0.72 : 0),
                              lineWidth: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onChange(of: time.timerFinished) { _, finished in
            if finished && blinkTimer { startPulse(isPower: false) }
        }
        .onChange(of: batteryState) { before, after in
            if before != nil && after != nil && blinkBattery { startPulse(isPower: true) }
        }
        .task(id: pulse) { await pulseAttention() }
        .onAppear { batteryMonitor.attach(batteryPanelID) }
        .onDisappear { batteryMonitor.detach(batteryPanelID) }
    }

    @MainActor
    private func openScreenshotTools() async {
        guard !openingScreenshot else { return }
        openingScreenshot = true
        defer { openingScreenshot = false }
        let workspace = NSWorkspace.shared
        let tools = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app", isDirectory: true)
        guard Bundle(url: tools)?.bundleIdentifier == "com.apple.screenshot.launcher" else {
            screenshotUnavailable = true
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        configuration.allowsRunningApplicationSubstitution = false
        do {
            let active = try await workspace.openApplication(at: tools, configuration: configuration)
            // Apple's short-lived launcher can exit immediately after handing
            // off to the system capture UI; its returned identifier can be nil.
            if let identifier = active.bundleIdentifier, identifier != "com.apple.screenshot.launcher" {
                screenshotUnavailable = true
                return
            }
        } catch {
            screenshotUnavailable = true
        }
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 12) {
            BatteryCard(snapshot: battery)
            MusicControls()
            switch page {
            case .timer: timerCard
            case .stopwatch: stopwatchCard
            case .clipboard: ClipboardPanel()
            case .hiit: TrainingPanel(time: time, tabata: false, animateTicks: animateTicks)
            case .tabata: TrainingPanel(time: time, tabata: true, animateTicks: animateTicks)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func startPulse(isPower: Bool) {
        let now = ContinuousClock.now
        if let lastPulse, lastPulse.duration(to: now) < .seconds(3) { return }
        lastPulse = now
        powerPulse = isPower
        pulse &+= 1
    }

    private func pulseAttention() async {
        guard pulse > 0 else { return }
        defer { glow = false }
        let clock = ContinuousClock()
        do {
            if reduceMotion {
                glow = true
                try await clock.sleep(for: .seconds(2))
            } else {
                for _ in 0..<2 {
                    withAnimation(.easeInOut(duration: 0.3)) { glow = true }
                    try await clock.sleep(for: .milliseconds(550))
                    withAnimation(.easeInOut(duration: 0.3)) { glow = false }
                    try await clock.sleep(for: .milliseconds(550))
                }
            }
        } catch {
            // Closing the panel or superseding the hint cancels its animation.
        }
    }

    private func toggleShelf() {
        showingSystemVolume = false
        showingAgenda = false
        editingAppearance = false
        editingAudio = false
        showingFileShelf.toggle()
    }

    private func toggleAgenda() {
        showingSystemVolume = false
        showingFileShelf = false
        editingAppearance = false
        editingAudio = false
        showingAgenda.toggle()
    }

    private var header: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(Page.allCases) { tab in
                    let selected = !showingSystemVolume && !showingAgenda && !showingFileShelf && page == tab
                    Button {
                        page = tab
                        showingSystemVolume = false
                        editingAppearance = false
                        editingAudio = false
                        showingFileShelf = false
                        showingAgenda = false
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 26)
                            .contentShape(Rectangle())
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .background {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(selected ? timerAccent.opacity(0.23) : .clear)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .frame(minWidth: 0, maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Zeitwerkzeug")
            if shelfPinned {
                Button { toggleShelf() } label: {
                    Image(systemName: "tray")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 27, height: 27)
                        .background(.primary.opacity(showingFileShelf ? 0.17 : 0.06),
                                    in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dateiablage")
                .accessibilityAddTraits(showingFileShelf ? .isSelected : [])
            }
            Menu {
                Picker("Sprache", selection: $language) {
                    Text(verbatim: "Deutsch").tag("de")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Français").tag("fr")
                    Text(verbatim: "Español").tag("es")
                }
                Picker("Design", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Hell").tag("light")
                    Text("Dunkel").tag("dark")
                }
                if #available(macOS 15, *), !inDashboardWindow {
                    Button {
                        openWindow(id: PilotWindow.dashboard)
                        NSApp.activate()
                    } label: {
                        Label("Dashboard als Fenster öffnen", systemImage: "macwindow")
                    }
                }
                Button {
                    notchPreviewUnavailable = !CompactNotchPreview.shared.show(time: time, locale: locale)
                } label: {
                    Label("Notch-Vorschau anzeigen", systemImage: "macbook")
                }
                Button {
                    notchPreviewUnavailable = !CompactNotchPreview.shared.show(time: time, locale: locale, live: true)
                } label: {
                    Label("Timer an der Notch anzeigen", systemImage: "timer")
                }
                .disabled(!NotchGeometry.supportsLiveCountdown(time.timerStatus))
                Button("Notch-Anzeige ausblenden") {
                    CompactNotchPreview.shared.hide()
                    notchPreviewUnavailable = false
                }
                Button("Farben & Hinweise") { showingSystemVolume = false; showingAgenda = false; showingFileShelf = false; editingAudio = false; editingAppearance = true }
                Button("Töne & Ansagen") { showingSystemVolume = false; showingAgenda = false; showingFileShelf = false; editingAppearance = false; editingAudio = true }
                Button {
                    showingAgenda = false
                    showingFileShelf = false
                    editingAppearance = false
                    editingAudio = false
                    showingSystemVolume.toggle()
                } label: {
                    Label("Systemlautstärke", systemImage: "speaker.wave.2")
                }
                Button { toggleAgenda() } label: {
                    Label("Kalender", systemImage: "calendar")
                }
                Button { toggleShelf() } label: {
                    Label("Dateiablage", systemImage: "tray")
                }
                Toggle("Dateiablage anheften", isOn: $shelfPinned)
                #if canImport(Translation)
                if #available(macOS 15, *) {
                    Button {
                        if let fallbackOpenTranslation {
                            fallbackOpenTranslation()
                        } else {
                            openWindow(id: "pilot.quick-translation")
                            NSApp.activate()
                        }
                    } label: {
                        Label("Schnellübersetzung", systemImage: "character.bubble")
                    }
                } else {
                    Text("Schnellübersetzung ab macOS 15")
                }
                #else
                Text("Schnellübersetzung ist in diesem Build nicht verfügbar.")
                #endif
                Button {
                    Task { await openScreenshotTools() }
                } label: {
                    Label("Bildschirmfoto", systemImage: "camera.viewfinder")
                }
                .disabled(openingScreenshot)
                Divider()
                Section {
                    Text(verbatim: "© 2026 Michael Koch")
                    if let profile = URL(string: "https://github.com/michkffm") {
                        Link(destination: profile) {
                            Label {
                                Text(verbatim: "GitHub · michkffm")
                            } icon: {
                                if let avatar = Self.authorAvatar {
                                    Image(nsImage: avatar)
                                } else {
                                    Image(systemName: "link")
                                }
                            }
                        }
                    }
                    if let support = URL(string: "https://www.buymeacoffee.com/michkffm") {
                        Link(destination: support) {
                            Label("Kaffee spendieren", systemImage: "cup.and.saucer")
                        }
                    }
                }
                Divider()
                Button("Notch-Pilot beenden") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 27, height: 27)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 28)
            .accessibilityLabel("Einstellungen")
        }
    }

    private var timerCard: some View {
        VStack(spacing: 11) {
            if time.trainingIsFocus, let phase = time.trainingPhase {
                VStack(spacing: 2) {
                    Label(phase.kind == .work ? "Fokusphase" : "Kurze Pause",
                          systemImage: phase.kind == .work ? "scope" : "cup.and.saucer")
                        .font(.headline)
                    Text("Block \(phase.round) von \(phase.rounds)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if time.timerDeadline != nil {
                TimelineView(.periodic(from: .now, by: animateTicks ? 0.5 : 1)) { context in
                    timerDial(time.timerRemaining, total: time.timerTotal, status: "Restzeit",
                              activeTickOpacity: tickOpacity(at: context.date, enabled: animateTicks))
                }
            } else if time.timerPaused {
                timerDial(time.timerRemaining, total: time.timerTotal, status: "Pausiert")
            } else if time.timerFinished {
                timerDial(.zero, total: time.timerTotal,
                          status: time.trainingIsFocus ? "Fokus beendet" : "Zeit abgelaufen")
            } else {
                let saved = Duration.seconds(lastTimerSeconds)
                timerDial(saved, total: saved, status: "Bereit")
            }

            if timerActive {
                HStack(spacing: 8) {
                    Button { time.cancelTimer() } label: {
                        Text("Abbrechen").frame(maxWidth: .infinity)
                    }
                    Button {
                        if time.timerPaused { time.resumeTimer() } else { time.pauseTimer() }
                    } label: {
                        Label(time.timerPaused ? "Fortsetzen" : "Pause",
                              systemImage: time.timerPaused ? "play.fill" : "pause.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(timerAccent)
                }
            } else {
                HStack(spacing: 6) {
                    ForEach([1, 5, 15, 25], id: \.self) { preset in
                        Button("\(preset) min") { startTimer(preset * 60) }
                            .frame(maxWidth: .infinity)
                            .help("Schnellstart")
                    }
                    Button {
                        customTime.toggle()
                        if customTime {
                            minutes = String(lastTimerSeconds / 60)
                            seconds = String(lastTimerSeconds % 60)
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Eigene Dauer")
                    .help("Eigene Dauer einstellen")
                }

                if customTime {
                    HStack(spacing: 8) {
                        TextField("Minuten", text: $minutes).frame(width: 62)
                        TextField("Sekunden", text: $seconds).frame(width: 72)
                        Spacer()
                        Button("Start") {
                            if let customDuration { startTimer(customDuration) }
                        }
                        .disabled(customDuration == nil)
                        .buttonStyle(.borderedProminent)
                        .tint(timerAccent)
                    }
                    .textFieldStyle(.roundedBorder)
                } else {
                    Button {
                        startTimer(lastTimerSeconds)
                    } label: {
                        Label(time.timerFinished ? "Erneut starten" : "Timer starten", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(timerAccent)

                    Button {
                        if time.beginFocus() { customTime = false }
                    } label: {
                        Label("Fokus 25/5 starten", systemImage: "scope")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .help("Vier Fokusblöcke mit je 25 Minuten und 5 Minuten Pause dazwischen.")
                }
            }
        }
        .padding(12)
        .pilotCard()
    }

    private func timerDial(_ remaining: Duration, total: Duration, status: LocalizedStringKey,
                           activeTickOpacity: Double = 1) -> some View {
        PilotDial(
            value: TimingDisplay.clockText(remaining, roundUp: true),
            status: status,
            fraction: total > .zero ? 1 - TimingDisplay.countdownFraction(remaining: remaining, total: total) : 0,
            accent: timerAccent,
            showsHand: false,
            activeTickOpacity: activeTickOpacity
        )
    }

    private func startTimer(_ seconds: Int) {
        guard time.startTimer(seconds: seconds) else { return }
        lastTimerSeconds = seconds
        customTime = false
    }

    private var stopwatchCard: some View {
        VStack(spacing: 11) {
            if time.stopwatchRunning {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    stopwatchDial(time.stopwatchElapsed, status: "Läuft",
                                  activeTickOpacity: tickOpacity(at: context.date, enabled: animateTicks))
                }
            } else {
                let elapsed = time.stopwatchElapsed
                stopwatchDial(elapsed, status: elapsed > .zero ? "Angehalten" : "Bereit")
            }

            HStack(spacing: 7) {
                Button {
                    if time.stopwatchRunning { time.stopStopwatch() } else { time.startStopwatch() }
                } label: {
                    Label(time.stopwatchRunning ? "Stopp" : time.stopwatchElapsed > .zero ? "Fortsetzen" : "Start",
                          systemImage: time.stopwatchRunning ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(stopwatchAccent)

                Button("Runde") { time.recordLap() }
                    .disabled(!time.stopwatchRunning)
                Button("Zurücksetzen") { time.resetStopwatch() }
                    .disabled(time.stopwatchRunning || time.stopwatchElapsed == .zero)
                    .accessibilityLabel("Stoppuhr zurücksetzen")
            }

            LapBoard(splits: time.lapTimes)
            if !time.lapTimes.isEmpty {
                HStack {
                    if let lastExport {
                        Text(lastExport ? "CSV gespeichert" : "CSV konnte nicht gespeichert werden")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Menu("CSV exportieren …") {
                        Button("Standard-CSV") { LapExport.save(time.lapTimes, format: .standard) { lastExport = $0 } }
                        Button("Excel (Deutsch)") { LapExport.save(time.lapTimes, format: .germanExcel) { lastExport = $0 } }
                    }
                    .fixedSize()
                    .help("Beim Speichern können Sie einen OneDrive-Ordner wählen.")
                }
            }

        }
        .padding(12)
        .pilotCard()
    }

    private func stopwatchDial(_ elapsed: Duration, status: LocalizedStringKey,
                               activeTickOpacity: Double = 1) -> some View {
        PilotDial(
            value: TimingDisplay.stopwatchText(elapsed)
                .replacingOccurrences(of: ".", with: locale.decimalSeparator ?? "."),
            status: status,
            fraction: TimingDisplay.secondHand(elapsed),
            accent: stopwatchAccent,
            showsHand: true,
            activeTickOpacity: activeTickOpacity
        )
    }
}

private func tickOpacity(at date: Date, enabled: Bool) -> Double {
    guard enabled else { return 1 }
    return Int((date.timeIntervalSinceReferenceDate * 2).rounded(.down)).isMultiple(of: 2) ? 0.28 : 1
}

private struct TrainingPanel: View {
    let time: PilotTimeModel
    let tabata: Bool
    let animateTicks: Bool
    @Environment(\.pilotPalette) private var palette
    @AppStorage private var work: Int
    @AppStorage private var rest: Int
    @AppStorage private var rounds: Int
    @AppStorage private var preparation: Int

    init(time: PilotTimeModel, tabata: Bool, animateTicks: Bool) {
        self.time = time
        self.tabata = tabata
        self.animateTicks = animateTicks
        let key = tabata ? "tabata" : "hiit"
        _work = AppStorage(wrappedValue: tabata ? 20 : 30, "training.\(key).work")
        _rest = AppStorage(wrappedValue: tabata ? 10 : 15, "training.\(key).rest")
        _rounds = AppStorage(wrappedValue: tabata ? 8 : 10, "training.\(key).rounds")
        _preparation = AppStorage(wrappedValue: 3, "training.\(key).preparation")
    }

    private var plan: TrainingPlan? { TrainingPlan(work: work, rest: rest, rounds: rounds, preparation: preparation) }

    var body: some View {
        VStack(spacing: 9) {
            if let phase = time.trainingPhase, !time.trainingIsFocus {
                HStack {
                    Label(phaseText(phase.kind), systemImage: phase.kind == .work ? "flame" : "clock")
                        .font(.headline)
                    Text(time.trainingIsTabata ? "Tabata" : "HIIT")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text("Runde \(phase.round) von \(phase.rounds)").font(.subheadline.monospacedDigit())
                if time.timerPaused {
                    dial(status: "Pausiert", opacity: 1)
                } else {
                    TimelineView(.periodic(from: .now, by: animateTicks ? 0.5 : 1)) { ctx in
                        dial(status: "Restzeit", opacity: tickOpacity(at: ctx.date, enabled: animateTicks))
                    }
                }
                if let next = time.nextTrainingPhase {
                    HStack {
                        Text("Danach")
                        Text(phaseText(next.kind)).fontWeight(.semibold)
                        Text("· \(next.seconds) Sek.")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Letzte Phase").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    phaseStepButton(.previous, title: "Vorherige Phase", symbol: "backward.end.fill")
                    phaseStepButton(.next, title: "Nächste Phase", symbol: "forward.end.fill")
                }
                .controlSize(.small)
                HStack {
                    Button("Abbrechen") { time.cancelTimer() }
                    Button(time.timerPaused ? "Fortsetzen" : "Pause") {
                        if time.timerPaused { time.resumeTimer() } else { time.pauseTimer() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.color(.header))
                }
            } else {
                if time.trainingFinished, !time.trainingIsFocus {
                    Label("Training beendet", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(tabata ? "Tabata" : "HIIT").font(.headline)
                    Spacer()
                    Button("Vorlage laden") { applyDefault() }
                }
                HStack {
                    durationField("Belastung", value: $work)
                    durationField("Pause", value: $rest)
                    roundsField
                }
                HStack {
                    Text("Vorbereitung")
                    Picker("Vorbereitung", selection: $preparation) {
                        Text("Aus").tag(0)
                        Text("3 Sek.").tag(3)
                        Text("5 Sek.").tag(5)
                        Text("10 Sek.").tag(10)
                    }.labelsHidden()
                }
                Button {
                    if let plan { _ = time.beginTraining(plan, tabata: tabata) }
                } label: {
                    Label("Training starten", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .disabled(plan == nil || time.timerDeadline != nil || time.timerPaused)
                .buttonStyle(.borderedProminent)
                .tint(palette.color(.header))
            }
        }
        .padding(12)
        .pilotCard()
    }

    private func phaseStepButton(_ direction: TrainingPlan.PhaseDirection,
                                 title: LocalizedStringKey, symbol: String) -> some View {
        Button {
            time.moveTrainingPhase(direction)
        } label: {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity)
        }
        .disabled(!time.canMoveTrainingPhase(direction))
    }

    private var roundsField: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Runden").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 3) {
                TextField("Runden", value: $rounds, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 32, maxWidth: .infinity)
                Menu {
                    ForEach([4, 6, 8, 10, 12, 16, 20], id: \.self) { amount in
                        Button {
                            rounds = amount
                        } label: {
                            if rounds == amount {
                                Label(String(amount), systemImage: "checkmark")
                            } else {
                                Text(amount, format: .number)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 21, height: 19)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 24)
                .accessibilityLabel("Rundenzahl auswählen")
                .help("Rundenzahl auswählen")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func durationField(_ title: LocalizedStringKey, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number).textFieldStyle(.roundedBorder)
        }.frame(maxWidth: .infinity)
    }

    private func phaseText(_ kind: TrainingPlan.PhaseKind) -> LocalizedStringKey {
        switch kind {
        case .preparation: "Vorbereitung"
        case .work: "Belastung"
        case .rest: "Pause"
        }
    }

    private func dial(status: LocalizedStringKey, opacity: Double) -> some View {
        let remaining = time.timerRemaining
        return PilotDial(value: TimingDisplay.clockText(remaining, roundUp: true), status: status,
                         fraction: 1 - TimingDisplay.countdownFraction(remaining: remaining, total: time.timerTotal),
                         accent: palette.color(.header), showsHand: false, activeTickOpacity: opacity)
    }

    private func applyDefault() {
        work = tabata ? 20 : 30
        rest = tabata ? 10 : 15
        rounds = tabata ? 8 : 10
    }
}

private struct LapBoard: View {
    @Environment(\.locale) private var locale
    @Environment(\.pilotPalette) private var palette
    let splits: [Duration]

    var body: some View {
        let laps = TimingDisplay.lapIntervals(splits)
        let longest = laps.max() ?? .zero
        let fastest = laps.indices.min { laps[$0] < laps[$1] }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.color(.stopwatchAccent))
                    .accessibilityHidden(true)
                Text("Runden").font(.subheadline.weight(.semibold))
                Spacer()
                Text(laps.count, format: .number)
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .background(palette.color(.stopwatchAccent).opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Anzahl Runden")
            }
            if !laps.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(laps.indices.reversed(), id: \.self) { index in
                            let isFastest = laps.count > 1 && index == fastest
                            let color = palette.lap(index + 1)
                            VStack(spacing: 4) {
                                HStack {
                                    Text("Runde \(index + 1)")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(color.opacity(0.20), in: Capsule())
                                        .overlay { Capsule().strokeBorder(color.opacity(0.65), lineWidth: 1) }
                                    if isFastest {
                                        Label("Beste", systemImage: "star.fill")
                                            .font(.caption2).foregroundStyle(palette.color(.lapBest))
                                    }
                                    Spacer(minLength: 4)
                                    Text(TimingDisplay.stopwatchText(laps[index])
                                        .replacingOccurrences(of: ".", with: locale.decimalSeparator ?? "."))
                                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                                        .monospacedDigit()
                                }
                                GeometryReader { proxy in
                                    Capsule().fill(.secondary.opacity(0.13))
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(color)
                                                .frame(width: proxy.size.width *
                                                    TimingDisplay.countdownFraction(remaining: laps[index], total: longest))
                                        }
                                }
                                .frame(height: 3)
                                .accessibilityHidden(true)
                            }
                            .padding(.vertical, 3)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .frame(height: min(117, CGFloat(laps.count) * 32))
            }
        }
        .padding(8)
        .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
    }


}

private struct PilotDial: View {
    @Environment(\.pilotPalette) private var palette
    let value: String
    let status: LocalizedStringKey
    let fraction: Double
    let accent: Color
    let showsHand: Bool
    let activeTickOpacity: Double

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 4
                let count = min(60, max(0, Int((fraction * 60).rounded(.down))))
                let current = min(count, 59)
                let color = palette.color(showsHand ? .stopwatchRing : .timerRing)
                var background = Path()
                var painted = Path()
                var marker = Path()
                for index in 0..<60 {
                    let angle = Double(index) / 60 * .pi * 2 - .pi / 2
                    let length: CGFloat = index.isMultiple(of: 5) ? 9 : 5
                    let from = CGPoint(x: center.x + cos(angle) * (radius - length),
                                       y: center.y + sin(angle) * (radius - length))
                    let to = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                    if index == current && count < 60 && (count > 0 || activeTickOpacity < 1) {
                        marker.move(to: from); marker.addLine(to: to)
                    } else if index < count {
                        painted.move(to: from); painted.addLine(to: to)
                    } else {
                        background.move(to: from); background.addLine(to: to)
                    }
                }
                let stroke = StrokeStyle(lineWidth: 2.6, lineCap: .round)
                context.stroke(background, with: .color(accent.opacity(0.29)), style: stroke)
                context.stroke(painted, with: .color(color), style: stroke)
                context.stroke(marker, with: .color(color.opacity(activeTickOpacity)), style: stroke)
            }
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(size: value.count > 7 ? 27 : 36, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(status)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(status))
            .accessibilityValue(Text(value))
        }
        .frame(width: 166, height: 166)
        .frame(maxWidth: .infinity)
    }
}

private struct BatteryCard: View {
    @Environment(\.pilotPalette) private var palette
    let snapshot: BatterySnapshot?

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            Group {
                if let snapshot {
                    let signal = BatterySignal(percentage: snapshot.percentage, mode: snapshot.mode,
                                               actualFull: snapshot.actualFull)
                    HStack(spacing: 7) {
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(.secondary.opacity(0.58), lineWidth: 1.2)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(tint(signal, mode: snapshot.mode))
                                .frame(width: CGFloat(snapshot.percentage) / 100 * 28, height: 8)
                                .padding(.leading, 2)
                        }
                        .frame(width: 32, height: 12)
                        .overlay(alignment: .trailing) {
                            Capsule().fill(.secondary.opacity(0.60))
                                .frame(width: 2, height: 5).offset(x: 2)
                        }
                        .accessibilityHidden(true)
                        Text("\(snapshot.percentage) %")
                            .font(.caption.weight(.semibold).monospacedDigit())
                        switch signal {
                        case .critical:
                            Label("Akku kritisch", systemImage: "exclamationmark.circle")
                        case .low:
                            Label("Akku niedrig", systemImage: "exclamationmark.circle")
                        case .chargingOrFull where snapshot.mode == .battery:
                            Label("Akku voll", systemImage: "checkmark.circle.fill")
                        default:
                            Label(modeLabel(snapshot.mode), systemImage: modeIcon(snapshot.mode))
                        }
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    Label("Akku nicht verfügbar", systemImage: "battery.0")
                }
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .pilotCard()
            Spacer(minLength: 0)
        }
    }

    private func tint(_ signal: BatterySignal, mode: BatteryPowerMode) -> Color {
        switch signal {
        case .chargingOrFull: palette.color(mode == .charging ? .batteryCharging : .batteryFull)
        case .low: palette.color(.batteryLow)
        case .critical: palette.color(.batteryCritical)
        case .normal: palette.color(mode == .pluggedIn ? .batteryPlugged : .batteryNormal)
        }
    }

    private func modeLabel(_ mode: BatteryPowerMode) -> LocalizedStringKey {
        switch mode {
        case .battery: "Akkubetrieb"
        case .pluggedIn: "Am Netz · lädt nicht"
        case .charging: "Wird geladen"
        case .full: "Voll geladen · am Netz"
        }
    }

    private func modeIcon(_ mode: BatteryPowerMode) -> String {
        switch mode {
        case .battery: "battery.75percent"
        case .pluggedIn: "powerplug"
        case .charging: "bolt.fill"
        case .full: "checkmark.circle.fill"
        }
    }
}

extension View {
    func pilotCard() -> some View {
        modifier(PilotCardStyle())
    }
}

private struct PilotCardStyle: ViewModifier {
    @Environment(\.pilotPalette) private var palette
    func body(content: Content) -> some View {
        content.background(palette.color(.surface).opacity(0.075), in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
#else
@main struct NotchPilotApp {
    static func main() { print("Notch-Pilot benötigt macOS 14 oder neuer.") }
}
#endif
