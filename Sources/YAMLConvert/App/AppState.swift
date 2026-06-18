import Foundation
import SwiftUI
import AppKit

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

    /// Create a new empty document. Uses pasteboard content only if it is valid YAML or JSON.
    func newDocument() {
        let doc = Document()

        if let pbString = NSPasteboard.general.string(forType: .string),
           !pbString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Try JSON first (JSON is valid YAML 1.2, so YAML parse would steal it)
            if let value = try? ConversionEngine.parseJSON(pbString) {
                doc.jsonText = pbString
                doc.yamlText = (try? ConversionEngine.toYAML(value, pretty: true)) ?? ""
                doc.activeFormat = .json
                doc.editingPane = .json
                doc.title = "Untitled (from Pasteboard)"
                doc.fromPasteboard = true
                doc.isDirty = true
            } else if let value = try? ConversionEngine.parseYAML(pbString),
                      (value is [String: Any] || value is [Any]) {
                doc.yamlText = pbString
                doc.jsonText = (try? ConversionEngine.toJSON(value, pretty: true)) ?? ""
                doc.activeFormat = .yaml
                doc.editingPane = .yaml
                doc.title = "Untitled (from Pasteboard)"
                doc.fromPasteboard = true
                doc.isDirty = true
            }
            // else: pasteboard content is neither valid YAML nor JSON — leave doc empty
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
            saveActiveDocument(format: doc.editingPane)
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
            if let str = try? String(contentsOf: url, encoding: .utf8) {
                if let value = try? ConversionEngine.parseYAML(str),
                   (value is [String: Any] || value is [Any]) {
                    doc.yamlText = str; doc.activeFormat = .yaml; doc.editingPane = .yaml
                } else if (try? ConversionEngine.parseJSON(str)) != nil {
                    doc.jsonText = str; doc.activeFormat = .json; doc.editingPane = .json
                } else {
                    // Neither parsed but user opened it — show raw in YAML pane
                    doc.yamlText = str; doc.activeFormat = .yaml; doc.editingPane = .yaml
                }
            }
            documents.append(doc)
            activeDocumentID = doc.id
        }
    }

    /// Open a new document from a string (drag-drop).
    /// Only accepts content that is valid YAML or JSON.
    func openDocument(from string: String, title: String = "Untitled") {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let doc = Document()
        doc.title = title
        doc.isDirty = true

        // Try JSON first (JSON is valid YAML 1.2 — YAML parse would steal it)
        if let value = try? ConversionEngine.parseJSON(trimmed) {
            doc.jsonText = trimmed
            doc.yamlText = (try? ConversionEngine.toYAML(value, pretty: true)) ?? ""
            doc.activeFormat = .json
            doc.editingPane = .json
        } else if let value = try? ConversionEngine.parseYAML(trimmed),
                  (value is [String: Any] || value is [Any]) {
            doc.yamlText = trimmed
            doc.jsonText = (try? ConversionEngine.toJSON(value, pretty: true)) ?? ""
            doc.activeFormat = .yaml
            doc.editingPane = .yaml
        } else {
            // Neither valid YAML nor JSON — don't create a document
            return
        }

        documents.append(doc)
        activeDocumentID = doc.id
    }

    /// Save the active document
    func saveActiveDocument(format: DocumentFormat) {
        guard let doc = activeDocument else { return }

        if let existingURL = doc.fileURL {
            do {
                let saveFormat: DocumentFormat
                let ext = existingURL.pathExtension.lowercased()
                if (format == .json && ext == "json") || (format == .yaml && (ext == "yaml" || ext == "yml")) {
                    saveFormat = ext == "json" ? .json : .yaml
                } else {
                    saveFormat = format
                }
                try doc.save(to: existingURL, format: saveFormat)
            } catch {
                doc.lastError = error.localizedDescription
            }
        } else {
            saveDocumentAs(doc: doc, format: format)
        }
    }

    /// Save a document with a file dialog
    func saveDocumentAs(doc: Document, format: DocumentFormat) {
        let panel = NSSavePanel()
        panel.title = "Save Document"
        panel.nameFieldStringValue = doc.title
        panel.allowedContentTypes = format == .yaml
            ? [.yaml, .init(filenameExtension: "yml")!]
            : [.json]

        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try doc.save(to: url, format: format)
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
