#if os(macOS)
import AppKit
import CryptoKit
import Foundation
import Observation
import Security
import SwiftUI
import UniformTypeIdentifiers
#if SWIFT_PACKAGE
import PilotCore
#endif

/// This vault uses an app-owned, non-synchronizing key and writes only ciphertext.
/// Files explicitly exported by the user are intentionally readable, outside this vault.
private actor ClipboardVault {
    private enum VaultError: Error { case keychain, corrupt, tooLarge }
    private var latestRevision = 0
    private var cachedKey: SymmetricKey?
    private let namespace = Bundle.main.bundleIdentifier ?? "com.michkffm.notchpilot"

    func load() throws -> [ClipboardClip] {
        let file = try location()
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let values = try file.resourceValues(forKeys: [.fileSizeKey])
        guard let size = values.fileSize, size < 110_000_000 else { throw VaultError.tooLarge }
        let sealed = try AES.GCM.SealedBox(combined: Data(contentsOf: file))
        let clear = try AES.GCM.open(sealed, using: key(create: false))
        return try JSONDecoder().decode([ClipboardClip].self, from: clear)
    }

    func save(_ clips: [ClipboardClip], revision: Int) throws {
        guard revision >= latestRevision else { return }
        latestRevision = revision
        let file = try location()
        if clips.isEmpty {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
            return
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let clear = try JSONEncoder().encode(clips)
        guard let encrypted = try AES.GCM.seal(clear, using: key(create: true)).combined
        else { throw VaultError.corrupt }
        try encrypted.write(to: file, options: .atomic)
    }

    private func location() throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: false)
        return root.appendingPathComponent(namespace, isDirectory: true)
            .appendingPathComponent("ClipboardHistory.enc")
    }

    private func key(create: Bool) throws -> SymmetricKey {
        if let cachedKey { return cachedKey }
        let attrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: namespace + ".clipboard",
            kSecAttrAccount as String: "history-key-v1",
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        var query = attrs
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            let loaded = SymmetricKey(data: data)
            cachedKey = loaded
            return loaded
        }
        guard status == errSecItemNotFound, create else { throw VaultError.keychain }
        let fresh = SymmetricKey(size: .bits256)
        var item = attrs
        item[kSecValueData as String] = fresh.withUnsafeBytes { Data($0) }
        let added = SecItemAdd(item as CFDictionary, nil)
        if added == errSecDuplicateItem { return try key(create: false) }
        guard added == errSecSuccess else { throw VaultError.keychain }
        cachedKey = fresh
        return fresh
    }
}

@MainActor
@Observable
private final class ClipboardModel {
    static let shared = ClipboardModel()
    private(set) var history = ClipboardHistory()
    private(set) var active = false
    private(set) var loaded = false
    private(set) var notice: LocalizedStringKey?
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var write: Task<Void, Never>?
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var count: Int?
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private let vault = ClipboardVault()

    func load() async {
        guard !loaded, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let stored = try await vault.load()
            history = ClipboardHistory(clips: stored)
            loaded = true
            if history.clips.count != stored.count { persist() }
            else { scheduleExpiry() }
        } catch {
            notice = "Der lokale Verlauf ließ sich nicht entschlüsseln."
        }
    }

    func toggleCapture() {
        if active {
            stop()
            return
        }
        guard loaded else { return }
        let board = NSPasteboard.general
        if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny {
            notice = "macOS verweigert Notch-Pilot den Zugriff auf die Zwischenablage."
            return
        }
        count = board.changeCount // Do not collect anything copied before opt-in.
        active = true
        notice = nil
        watcher = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await ContinuousClock().sleep(for: .seconds(1), tolerance: .milliseconds(250))
                } catch { break }
                self?.captureIfChanged()
            }
        }
    }

    func copy(_ id: UUID) {
        // Do not touch the system clipboard if this row expired or disappeared
        // after the panel rendered it.
        guard let clip = history.availableClip(id, at: .now) else {
            notice = "Auswahl nicht mehr verfügbar. Bitte erneut auswählen."
            return
        }
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(clip.text, forType: .string) {
            count = board.changeCount
            notice = "Kopiert"
        } else {
            notice = "Der Eintrag konnte nicht kopiert werden."
        }
    }

    func remove(_ ids: Set<UUID>) {
        history.remove(ids)
        notice = nil
        persist()
    }

    func export(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        guard history.exportSelection(ids, at: .now) != nil else {
            notice = "Auswahl nicht mehr verfügbar. Bitte erneut auswählen."
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Notch-Pilot-Clips.txt"
        panel.canCreateDirectories = true
        // Explicit user selection of the path, including a synced OneDrive folder.
        panel.begin { [weak self] result in
            MainActor.assumeIsolated {
                guard result == .OK, let url = panel.url, let self else { return }
                // Do not retain or export text removed while the dialog was open.
                guard let chosen = self.history.exportSelection(ids, at: .now) else {
                    self.notice = "Auswahl nicht mehr verfügbar. Bitte erneut auswählen."
                    return
                }
                do {
                    try chosen.map(\.text).joined(separator: "\n\n").write(to: url, atomically: true, encoding: .utf8)
                    self.notice = "Auswahl gespeichert"
                } catch {
                    self.notice = "Die Auswahl konnte nicht gespeichert werden."
                }
            }
        }
    }

    private func stop() {
        watcher?.cancel()
        watcher = nil
        active = false
    }

    private func captureIfChanged() {
        guard active else { return }
        let board = NSPasteboard.general
        let currentCount = board.changeCount
        // Check access even when the clipboard owner is unchanged. Reuse
        // this opted-in check so denial cancels the existing watcher.
        if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny {
            stop()
            notice = "macOS verweigert Notch-Pilot den Zugriff auf die Zwischenablage."
            return
        }
        guard count != currentCount else { return }
        count = currentCount
        guard let items = board.pasteboardItems,
              ClipboardHistory.allowsCapture(from: items.flatMap { $0.types.map(\.rawValue) })
        else { return }
        let values = items.prefix(20).compactMap { item -> String? in
            guard !item.types.contains(.fileURL) else { return nil }
            return item.string(forType: .string) ?? item.string(forType: .URL)
        }
        // Do not store data if the clipboard changed while the types were being inspected.
        guard board.changeCount == currentCount else { return }
        let now = Date()
        let changed = values.reduce(false) { history.record($1, at: now) || $0 }
        if changed { persist() }
    }

    private func persist() {
        revision += 1
        let tag = revision
        let entries = history.clips
        write?.cancel()
        write = Task { @MainActor [weak self, vault] in
            do {
                try Task.checkCancellation()
                try await vault.save(entries, revision: tag)
            } catch is CancellationError {
                // Superseded by a newer complete snapshot.
            } catch {
                self?.stop()
                self?.notice = "Der lokale Verlauf konnte nicht gespeichert werden."
            }
        }
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        expiry?.cancel()
        guard let oldest = history.clips.last else { return }
        let due = oldest.copiedAt.addingTimeInterval(ClipboardHistory.retention)
        expiry = Task { @MainActor [weak self] in
            do {
                try await ContinuousClock().sleep(for: .seconds(max(0.05, due.timeIntervalSinceNow)),
                                                   tolerance: .seconds(1))
            } catch { return }
            guard let self else { return }
            if self.history.prune(at: .now) { self.persist() }
            else { self.scheduleExpiry() }
        }
    }
}

struct ClipboardPanel: View {
    @State private var model = ClipboardModel.shared
    @State private var query = ""
    @State private var selection: Set<UUID> = []
    @State private var pendingDelete: Set<UUID> = []
    @State private var confirmDeletion = false

    private var hasSearch: Bool { query.contains { !$0.isWhitespace } }

    var body: some View {
        let matches = model.history.matching(query)
        let visibleSelected = matches.reduce(into: 0) { count, clip in
            if selection.contains(clip.id) { count += 1 }
        }
        let hiddenSelected = selection.count - visibleSelected
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Zwischenablage", systemImage: "clipboard")
                    .font(.headline)
                Spacer()
                Button(model.active ? "Pausieren" : "Aktivieren") { model.toggleCapture() }
                    .disabled(!model.loaded)
            }
            if !model.active {
                Text("Die Aufzeichnung ist aus. Inaktive Kopien werden nicht nachträglich erfasst.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField("Verlauf durchsuchen", text: $query)
                .textFieldStyle(.roundedBorder)
            if model.history.clips.isEmpty {
                Text("Noch keine Einträge")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 94)
            } else if matches.isEmpty {
                Text("Keine passenden Einträge")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 94)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(matches) { clip in
                            HStack(spacing: 8) {
                                Toggle(isOn: Binding(get: { selection.contains(clip.id) }, set: { on in
                                    if on { selection.insert(clip.id) } else { selection.remove(clip.id) }
                                })) {
                                    Text(verbatim: clip.text).lineLimit(1).truncationMode(.tail)
                                }
                                .toggleStyle(.checkbox)
                                Spacer(minLength: 4)
                                Button { model.copy(clip.id) } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Eintrag kopieren")
                            }
                            .padding(5)
                        }
                    }
                }
                .frame(height: 144)
            }

            if hasSearch && !matches.isEmpty {
                Button(visibleSelected == matches.count ? "Trefferauswahl aufheben" : "Alle Treffer auswählen") {
                    selection = ClipboardHistory.togglingVisibleSelection(Set(matches.map(\.id)), in: selection)
                }
                .controlSize(.small)
            }

            HStack {
                Text("\(selection.count) ausgewählt")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Löschen", role: .destructive) {
                    pendingDelete = selection
                    confirmDeletion = true
                }
                .disabled(selection.isEmpty)
                Button("Speichern …") { model.export(selection) }
                    .disabled(selection.isEmpty)
                    .help("Beim Speichern können Sie einen OneDrive-Ordner wählen.")
            }
            if hiddenSelected > 0 {
                HStack(spacing: 8) {
                    Text("Ausgewählt, aber durch die Suche ausgeblendet: \(hiddenSelected)")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Auswahl aufheben") { selection.removeAll() }
                        .controlSize(.small)
                }
            }
            if let notice = model.notice {
                Text(notice).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\(model.history.clips.count) von 1.000 · lokal · 24 Std.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(12)
        .pilotCard()
        .task { await model.load() }
        .onChange(of: model.history.clips.map(\.id)) { _, ids in
            selection.formIntersection(Set(ids))
        }
        .confirmationDialog("Ausgewählte Einträge löschen?", isPresented: $confirmDeletion) {
            Button("Auswahl löschen", role: .destructive) {
                model.remove(pendingDelete)
                selection.subtract(pendingDelete)
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}
#endif
