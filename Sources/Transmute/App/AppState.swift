import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Theme mode for the app
enum ThemeMode: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// User-facing settings
class AppSettings: ObservableObject {
    @Published var themeMode: ThemeMode = .system
    @Published var fontSize: Double = 14.0
    @Published var fontName: String = "SF Mono"
    @Published var autoConvert: Bool = true
    @Published var defaultFormat: DocumentFormat = .yaml
    @Published var showLineNumbers: Bool = true
    @Published var tabWidth: Int = 2

    /// Available monospace fonts on the system
    var availableMonospaceFonts: [String] {
        let monoFonts = NSFontManager.shared.availableFontFamilies.filter { family in
            guard let font = NSFont(name: family, size: 12) else { return false }
            return font.isFixedPitch || family.lowercased().contains("mono") || family.lowercased().contains("code")
        }
        return monoFonts.sorted()
    }
}

/// Global application state
class AppState: ObservableObject {
    @Published var documents: [Document] = []
    @Published var activeDocumentID: UUID?
    @Published var settings = AppSettings()

    var activeDocument: Document? {
        guard let id = activeDocumentID else { return nil }
        return documents.first { $0.id == id }
    }

    // MARK: - Document management

    /// Create a new empty document. Seeds from the pasteboard when its content is a
    /// recognized format — trusting an explicit pasteboard UTI when present, and
    /// otherwise sniffing the text (see `FormatDetector`).
    func newDocument() {
        let doc = Document()

        let pasteboard = NSPasteboard.general
        if let pbString = pasteboard.string(forType: .string),
           !pbString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let typeIDs = (pasteboard.types ?? []).map(\.rawValue)
            if let format = FormatDetector.resolve(text: pbString, typeIdentifiers: typeIDs) {
                doc.setSource(pbString, format: format)
                doc.title = "Untitled (from Pasteboard)"
                doc.fromPasteboard = true
                doc.isDirty = true
            }
            // else: pasteboard content isn't a recognized format — leave doc empty
        }

        documents.append(doc)
        activeDocumentID = doc.id

        // Show pasteboard notice if applicable and not permanently hidden
        if doc.fromPasteboard, !PreferencesStore.hidePasteboardNotice {
            doc.showPasteboardNotice = true
        }
    }

    /// Close a document tab by ID. Returns true if the tab was closed.
    @discardableResult
    func closeDocument(_ id: UUID, force: Bool = false) -> Bool {
        guard let doc = documents.first(where: { $0.id == id }) else { return false }

        // If dirty and not forced, caller should handle save dialog
        if doc.isDirty && !force {
            return false
        }

        documents.removeAll { $0.id == id }
        if activeDocumentID == id {
            activeDocumentID = documents.last?.id
        }
        return true
    }

    /// Close the tab with save/discard/cancel handling.
    /// - If 2+ tabs: close current tab (with save prompt if dirty).
    /// - If 1 tab: close the window (with save prompt if dirty).
    /// - Parameter onWindowClose: called when the single remaining tab should close the window.
    func closeCurrentTab(onWindowClose: @escaping () -> Void) {
        guard let activeID = activeDocumentID,
              let doc = documents.first(where: { $0.id == activeID })
        else { return }

        let count = documents.count

        // Define what happens after save/discard
        let performClose = {
            if count == 1 {
                // Last tab — close the window
                onWindowClose()
            } else {
                // Multiple tabs — just close this one
                _ = self.closeDocument(activeID, force: true)
            }
        }

        guard doc.isDirty else {
            performClose()
            return
        }

        // Dirty — show save dialog
        let alert = NSAlert()
        alert.messageText = "Do you want to save the changes made to “\(doc.title)”?"
        alert.informativeText = "Your changes will be lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveActiveDocument(format: doc.format(for: doc.editingPane))
            if doc.isDirty {
                // Save was deferred (no file URL) — don't close yet
                return
            }
            performClose()
        case .alertSecondButtonReturn:
            performClose()
        default:
            break // Cancel
        }
    }

    /// Open a document from a file URL — reuses existing tab if already open
    func openDocument(from url: URL) {
        // Check if already open
        if let existing = documents.first(where: { $0.fileURL == url }) {
            activeDocumentID = existing.id
            return
        }

        let doc = Document()
        do {
            try doc.load(from: url)
            documents.append(doc)
            activeDocumentID = doc.id
        } catch {
            // Load failed via parser, but still show raw content (user explicitly opened file)
            doc.title = url.lastPathComponent
            doc.fileURL = url
            let extFormat = DocumentFormat(fileExtension: url.pathExtension)
            if extFormat?.isBinary == true, let rawData = try? Data(contentsOf: url) {
                doc.setSource(rawData.hexString, format: extFormat!)
            } else if let str = try? String(contentsOf: url, encoding: .utf8) {
                // The extension is authoritative for a file the user explicitly opened;
                // fall back to content sniffing only if the extension is unknown.
                if let format = extFormat ?? FormatDetector.sniff(str) {
                    doc.setSource(str, format: format)
                } else {
                    // Nothing parsed but the user opened it — show raw in the left pane.
                    doc.leftText = str; doc.editingPane = .left
                }
            }
            documents.append(doc)
            activeDocumentID = doc.id
        }
    }

    /// Open a new document from a string (drag-drop). Trusts an explicit drag UTI
    /// (passed via `typeIdentifiers`) when present, otherwise sniffs the content.
    /// Only accepts content that resolves to a recognized format.
    func openDocument(from string: String, title: String = "Untitled", typeIdentifiers: [String] = []) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let format = FormatDetector.resolve(text: trimmed, typeIdentifiers: typeIdentifiers) else {
            // Not a recognized format — don't create a document.
            return
        }

        let doc = Document()
        doc.title = title
        doc.isDirty = true
        doc.setSource(trimmed, format: format)

        documents.append(doc)
        activeDocumentID = doc.id
    }

    /// Save the active document
    func saveActiveDocument(format: DocumentFormat) {
        guard let doc = activeDocument else { return }

        if let existingURL = doc.fileURL {
            do {
                // If the file's extension implies a concrete format, honor it.
                let saveFormat = Self.format(forExtension: existingURL.pathExtension) ?? format
                try doc.save(to: existingURL, as: saveFormat)
            } catch {
                doc.lastError = error.localizedDescription
            }
        } else {
            saveDocumentAs(doc: doc, format: format)
        }
    }

    /// Map a file extension to a concrete format, or nil if unknown.
    static func format(forExtension ext: String) -> DocumentFormat? {
        DocumentFormat(fileExtension: ext)
    }

    /// Allowed content types for the save panel, per format.
    static func contentTypes(for format: DocumentFormat) -> [UTType] {
        switch format {
        case .yaml: return [.yaml, UTType(filenameExtension: "yml")!]
        case .json: return [.json]
        case .toml: return [UTType(filenameExtension: "toml")!]
        case .toon: return [UTType(filenameExtension: "toon")!]
        case .messagePack: return [UTType(filenameExtension: "msgpack") ?? .data]
        case .cbor: return [UTType(filenameExtension: "cbor") ?? .data]
        }
    }

    /// Save a document with a file dialog
    func saveDocumentAs(doc: Document, format: DocumentFormat) {
        let panel = NSSavePanel()
        panel.title = "Save Document"
        panel.nameFieldStringValue = doc.title
        panel.allowedContentTypes = Self.contentTypes(for: format)

        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try doc.save(to: url, as: format)
                // Update active document if needed
                if self?.activeDocumentID == doc.id {
                    self?.objectWillChange.send()
                }
            } catch {
                doc.lastError = error.localizedDescription
            }
        }
    }
}
