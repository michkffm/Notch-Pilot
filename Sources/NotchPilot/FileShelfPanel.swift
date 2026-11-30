#if os(macOS)
import AppKit
import Foundation
import SwiftUI
#if SWIFT_PACKAGE
import PilotCore
#endif

@MainActor
@Observable
private final class ShelfSession {
    static let shared = ShelfSession()

    private(set) var shelf = FileShelf()
    @ObservationIgnored private var picker: NSOpenPanel?
    var hasRoom: Bool { shelf.items.count < FileShelf.capacity }

    func accept(_ urls: [URL]) -> Bool {
        var added = false
        for url in urls.prefix(FileShelf.capacity) where shelf.items.count < FileShelf.capacity {
            if shelf.add(url) { added = true }
        }
        return added
    }

    func remove(_ url: URL) { shelf.remove(url) }
    func clear() { shelf.clear() }

    func chooseFiles() {
        guard hasRoom, picker == nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        picker = panel
        panel.begin { [weak self] answer in
            guard let self, let active = self.picker else { return }
            defer { self.picker = nil }
            guard answer == .OK else { return }
            _ = self.accept(active.urls)
        }
    }
}

@MainActor
struct FileShelfPanel: View {
    @State private var model = ShelfSession.shared
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Dateiablage", systemImage: "tray")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Schließen", action: close)
            }
            HStack(spacing: 8) {
                Button("Dateien wählen", action: model.chooseFiles)
                    .disabled(!model.hasRoom)
                Button("Ablage leeren") { model.clear() }
                    .disabled(model.shelf.items.isEmpty)
                Spacer(minLength: 0)
            }
            .controlSize(.small)
            Text("Bis zu 20 Verweise bis zum Beenden der App.")
                .font(.caption).foregroundStyle(.secondary)
            if !model.hasRoom {
                Text("Die Ablage ist voll.").font(.caption).foregroundStyle(.secondary)
            } else if model.shelf.items.isEmpty {
                Text("Keine Dateien abgelegt.").font(.caption).foregroundStyle(.secondary)
            }
            if !model.shelf.items.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.shelf.items, id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(systemName: "doc").accessibilityHidden(true)
                                Text(verbatim: url.lastPathComponent)
                                    .lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                } label: {
                                    Label("Im Finder anzeigen", systemImage: "folder")
                                        .labelStyle(.iconOnly)
                                }
                                .buttonStyle(.borderless)
                                .help("Im Finder anzeigen")
                                Button { model.remove(url) } label: {
                                    Image(systemName: "xmark.circle").accessibilityLabel("Aus Ablage entfernen")
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(height: 142)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
