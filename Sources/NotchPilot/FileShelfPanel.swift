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
    private(set) var lastIntake: FileShelf.Intake?
    private(set) var unavailableReference: URL?
    private(set) var checkingReference = false
    @ObservationIgnored private var revealCandidate: URL?
    @ObservationIgnored private var picker: NSOpenPanel?
    var hasRoom: Bool { shelf.items.count < FileShelf.capacity }

    func accept(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty else { return false }
        let result = shelf.addBatch(urls)
        lastIntake = result
        return result.added > 0
    }

    func remove(_ url: URL) {
        shelf.remove(url)
        if unavailableReference == url { unavailableReference = nil }
        if revealCandidate == url { revealCandidate = nil }
        lastIntake = nil
    }

    func clear() {
        shelf.clear()
        unavailableReference = nil
        revealCandidate = nil
        lastIntake = nil
    }

    func reveal(_ url: URL) {
        guard !checkingReference, shelf.items.contains(url) else { return }
        checkingReference = true
        revealCandidate = url
        unavailableReference = nil
        Task { [weak self] in
            let exists = await Task.detached(priority: .userInitiated) {
                ShelfReferenceAvailability.canReveal(url)
            }.value
            guard let self else { return }
            defer {
                self.checkingReference = false
                self.revealCandidate = nil
            }
            // Do not reveal an entry that was removed while the check was in flight.
            guard self.revealCandidate == url, self.shelf.items.contains(url) else { return }
            if exists {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                self.unavailableReference = url
            }
        }
    }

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

/// Inspect metadata only, and only on a user's explicit Finder action.
enum ShelfReferenceAvailability {
    static func canReveal(_ reference: URL) -> Bool {
        guard reference.isFileURL else { return false }
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: reference.path, isDirectory: &directory) && !directory.boolValue
    }
}

/// The native drop contract, separate from the AppKit drag event lifecycle.
@MainActor
enum ShelfDropPayload {
    static func operation(enabled: Bool, pasteboard: NSPasteboard, available: NSDragOperation) -> NSDragOperation {
        guard enabled, pasteboard.types?.contains(.fileURL) == true else { return [] }
        if available.contains(.link) { return .link }
        return available.contains(.copy) ? .copy : []
    }

    static func fileURLs(in pasteboard: NSPasteboard) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: options) ?? []
        return objects.compactMap { $0 as? URL }
    }
}

/// Reads only the file URLs on the *dragging* pasteboard. No file promises,
/// temporary Transferable copies, general clipboard reads, or file I/O.
private struct ShelfDropReceiver: NSViewRepresentable {
    var enabled: Bool
    var accept: ([URL]) -> Bool
    var targeted: (Bool) -> Void

    func makeNSView(context: Context) -> DropView { DropView(frame: .zero) }

    func updateNSView(_ view: DropView, context: Context) {
        view.enabled = enabled
        view.accept = accept
        view.targeted = targeted
    }

    final class DropView: NSView {
        var enabled = true
        var accept: ([URL]) -> Bool = { _ in false }
        var targeted: (Bool) -> Void = { _ in }

        override init(frame: NSRect) {
            super.init(frame: frame)
            registerForDraggedTypes([.fileURL])
            setAccessibilityElement(false)
        }

        required init?(coder: NSCoder) { return nil }

        private func operation(_ sender: any NSDraggingInfo) -> NSDragOperation {
            ShelfDropPayload.operation(enabled: enabled, pasteboard: sender.draggingPasteboard,
                                       available: sender.draggingSourceOperationMask)
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let proposed = operation(sender)
            targeted(!proposed.isEmpty)
            return proposed
        }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let proposed = operation(sender)
            targeted(!proposed.isEmpty)
            return proposed
        }

        override func draggingExited(_ sender: (any NSDraggingInfo)?) { targeted(false) }

        override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            !operation(sender).isEmpty
        }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            defer { targeted(false) }
            guard !operation(sender).isEmpty else { return false }
            return accept(ShelfDropPayload.fileURLs(in: sender.draggingPasteboard))
        }
    }
}

/// Starts a native drag only after the user moves the mouse on a file row.
@MainActor
enum ShelfDragPayload {
    static func pasteboardItem(for url: URL, pressedURL: URL) -> NSPasteboardItem? {
        guard url == pressedURL, url.isFileURL else { return nil }
        let item = NSPasteboardItem()
        return item.setString(url.absoluteString, forType: .fileURL) ? item : nil
    }

    static func operation(for context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}

private struct ShelfDragSource: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> DragView { DragView(frame: .zero) }

    func updateNSView(_ view: DragView, context: Context) {
        view.url = url
    }

    final class DragView: NSView, NSDraggingSource {
        var url: URL? {
            didSet {
                // SwiftUI can update a row while a mouse gesture is in flight.
                if oldValue != url { start = nil }
            }
        }
        private var start: (event: NSEvent, url: URL)?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            start = url.map { (event, $0) }
        }

        override func mouseUp(with event: NSEvent) {
            start = nil
        }

        override func mouseDragged(with event: NSEvent) {
            guard let pressed = start else { return }
            let origin = pressed.event.locationInWindow
            let pointer = event.locationInWindow
            guard hypot(pointer.x - origin.x, pointer.y - origin.y) >= 4 else { return }
            start = nil
            guard let url, let writer = ShelfDragPayload.pasteboardItem(for: url, pressedURL: pressed.url),
                  let image = NSImage(systemSymbolName: "doc", accessibilityDescription: nil) else { return }
            let point = convert(origin, from: nil)
            let item = NSDraggingItem(pasteboardWriter: writer)
            item.setDraggingFrame(NSRect(x: point.x - 10, y: point.y - 12, width: 20, height: 24), contents: image)
            beginDraggingSession(with: [item], event: pressed.event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            ShelfDragPayload.operation(for: context)
        }
    }
}

@MainActor
struct FileShelfPanel: View {
    @State private var model = ShelfSession.shared
    @State private var dropTargeted = false
    @Environment(\.openWindow) private var openWindow
    var standalone = false
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Dateiablage", systemImage: "tray")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if !standalone {
                    Button("Schließen", action: close)
                }
            }
            HStack(spacing: 8) {
                Button("Dateien wählen", action: model.chooseFiles)
                    .disabled(!model.hasRoom)
                Button("Ablage leeren") { model.clear() }
                    .disabled(model.shelf.items.isEmpty)
                Spacer(minLength: 0)
            }
            .controlSize(.small)
            if #available(macOS 15, *), !standalone {
                Button("Ablagefenster öffnen", systemImage: "macwindow") {
                    openWindow(id: "pilot.file-shelf")
                    close()
                }
                .controlSize(.small)
            }
            if model.hasRoom {
                dropZone
            }
            Text("Bis zu 20 Verweise bis zum Beenden der App.")
                .font(.caption).foregroundStyle(.secondary)
            if let result = model.lastIntake, result.skipped > 0 {
                Text("Hinzugefügt: \(result.added) · Nicht übernommen: \(result.skipped)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !model.hasRoom {
                Text("Die Ablage ist voll.").font(.caption).foregroundStyle(.secondary)
            } else if model.shelf.items.isEmpty {
                Text("Keine Dateien abgelegt.").font(.caption).foregroundStyle(.secondary)
            }
            if !model.shelf.items.isEmpty {
                let repeatedNames = model.shelf.repeatedFileNames
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.shelf.items, id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(systemName: "doc").accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: url.lastPathComponent)
                                        .lineLimit(1).truncationMode(.middle)
                                    if model.unavailableReference == url {
                                        Text("Datei am gespeicherten Ort nicht erreichbar")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    if repeatedNames.contains(url.lastPathComponent) {
                                        let folder = (url.path as NSString).deletingLastPathComponent
                                        Text(verbatim: folder)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1).truncationMode(.middle)
                                            .help(Text(verbatim: folder))
                                    }
                                }
                                .accessibilityElement(children: .combine)
                                .overlay { ShelfDragSource(url: url).accessibilityHidden(true) }
                                Spacer(minLength: 0)
                                Button {
                                    model.reveal(url)
                                } label: {
                                    Label("Im Finder anzeigen", systemImage: "folder")
                                        .labelStyle(.iconOnly)
                                }
                                .buttonStyle(.borderless)
                                .help("Im Finder anzeigen")
                                .disabled(model.checkingReference)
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

    private var dropZone: some View {
        Label("Dateien hierher ziehen", systemImage: "tray.and.arrow.down")
            .font(.callout)
            .foregroundStyle(dropTargeted ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(dropTargeted ? 0.12 : 0))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                                  style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
                    .allowsHitTesting(false)
            }
            .overlay {
                ShelfDropReceiver(enabled: model.hasRoom, accept: model.accept) { targeted in
                    dropTargeted = targeted
                }
            }
    }
}
#endif
