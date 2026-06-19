import Foundation
import SwiftUI

/// One of the two editor panes. The document is pane-keyed rather than
/// format-keyed: each pane independently selects which `DocumentFormat` it
/// displays, so the converter is n-to-n across all registered formats.
enum Pane: String, CaseIterable, Identifiable {
    case left
    case right

    var id: String { rawValue }

    /// The other pane.
    var opposite: Pane { self == .left ? .right : .left }
}

/// Represents a single open document tab.
///
/// Conversion is hub-and-spoke through `ConversionEngine`: the `editingPane`
/// holds the source text, and the opposite pane is re-derived from it whenever
/// the source changes (or either pane's format changes).
class Document: Identifiable, ObservableObject, Equatable, Hashable {
    let id = UUID()

    // MARK: - Per-pane format selection

    @Published var leftFormat: DocumentFormat = .yaml
    @Published var rightFormat: DocumentFormat = .json

    // MARK: - Per-pane text

    @Published var leftText: String = ""
    @Published var rightText: String = ""

    /// Which pane the user is actively editing — the conversion source of truth.
    @Published var editingPane: Pane = .left

    // MARK: - Pane visibility

    @Published var showLeftPane: Bool = true
    @Published var showRightPane: Bool = true

    // MARK: - Document state

    @Published var fileURL: URL?
    @Published var isDirty: Bool = false
    @Published var title: String = "Untitled"
    @Published var lastError: String?

    /// Whether auto-conversion is enabled.
    @Published var autoConvert: Bool = true

    /// True if this document was populated from the pasteboard.
    @Published var fromPasteboard: Bool = false

    /// Show a brief overlay to let the user know content came from the pasteboard.
    @Published var showPasteboardNotice: Bool = false

    private var isUpdatingProgrammatically = false
    private var conversionDebounceWorkItem: DispatchWorkItem?

    init(title: String = "Untitled",
         leftFormat: DocumentFormat = .yaml,
         rightFormat: DocumentFormat = .json) {
        self.title = title
        self.leftFormat = leftFormat
        self.rightFormat = rightFormat
        self.editingPane = .left
    }

    // MARK: - Pane accessors

    func text(for pane: Pane) -> String {
        pane == .left ? leftText : rightText
    }

    func format(for pane: Pane) -> DocumentFormat {
        pane == .left ? leftFormat : rightFormat
    }

    private func setTextRaw(_ pane: Pane, _ text: String) {
        if pane == .left { leftText = text } else { rightText = text }
    }

    private func setFormatRaw(_ pane: Pane, _ format: DocumentFormat) {
        if pane == .left { leftFormat = format } else { rightFormat = format }
    }

    // MARK: - User actions

    /// Call when the user types in a pane's editor.
    func paneDidChange(_ pane: Pane, _ newText: String) {
        guard !isUpdatingProgrammatically else { return }
        editingPane = pane
        isDirty = true
        setTextRaw(pane, newText)
        if autoConvert {
            scheduleConversion(from: pane)
        }
    }

    /// Replace a pane's text directly (used by smart-paste). Does not trigger conversion.
    func setText(_ text: String, for pane: Pane) {
        setTextRaw(pane, text)
    }

    /// Change a pane's format. The editing pane's own text is converted in place
    /// (old format → new format); a non-editing pane is re-derived from the
    /// editing source. Either way the opposite pane is kept in sync.
    func changeFormat(of pane: Pane, to newFormat: DocumentFormat) {
        let oldFormat = format(for: pane)
        guard oldFormat != newFormat else { return }
        setFormatRaw(pane, newFormat)
        isDirty = true

        if pane == editingPane {
            let src = text(for: pane)
            if src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lastError = nil
            } else {
                do {
                    let converted = try ConversionEngine.convert(src, from: oldFormat, to: newFormat)
                    updateProgrammatically(pane, converted)
                    lastError = nil
                } catch {
                    // Leave the source text as-is and surface the failure.
                    lastError = error.localizedDescription
                    return
                }
            }
            convert(from: pane)
        } else {
            convert(from: editingPane)
        }
    }

    /// Manually (re-)derive the pane opposite `source` from the source pane's text.
    func convert(from source: Pane) {
        cancelDebounce()
        let target = source.opposite
        let sourceText = text(for: source)

        // An empty source clears the target rather than surfacing a parse error.
        guard !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            updateProgrammatically(target, "")
            lastError = nil
            return
        }

        do {
            let converted = try ConversionEngine.convert(
                sourceText, from: format(for: source), to: format(for: target)
            )
            updateProgrammatically(target, converted)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Pretty-print the currently active pane (and re-derive the opposite).
    func prettyPrint() {
        let pane = editingPane
        let fmt = format(for: pane)
        do {
            let value = try ConversionEngine.parse(text(for: pane), as: fmt)
            let pretty = try ConversionEngine.serialize(value, as: fmt, pretty: true)
            setTextRaw(pane, pretty)
            if autoConvert {
                convert(from: pane)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - Seeding / file IO

    /// Seed the document from source text known to be in `format`. The text lands
    /// in the pane already showing that format (preferring left); if neither pane
    /// shows it, the left pane adopts the format. That pane becomes the editing
    /// source and the opposite pane is derived.
    func setSource(_ text: String, format: DocumentFormat) {
        let pane: Pane
        if leftFormat == format {
            pane = .left
        } else if rightFormat == format {
            pane = .right
        } else {
            pane = .left
            setFormatRaw(.left, format)
        }
        setTextRaw(pane, text)
        editingPane = pane
        convert(from: pane)
    }

    /// Load content from a file, detecting the format by extension then content.
    func load(from url: URL) throws {
        let rawData = try Data(contentsOf: url)
        fileURL = url
        title = url.lastPathComponent
        isDirty = false

        if let fmt = DocumentFormat(fileExtension: url.pathExtension), fmt.isBinary {
            setSource(rawData.hexString, format: fmt)
        } else {
            guard let string = String(data: rawData, encoding: .utf8) else {
                throw ConversionError.encodingError
            }
            setSource(string, format: Document.detectFormat(for: url, content: string))
        }
    }

    /// Save the document's content serialized in `format` to disk.
    func save(to url: URL, as format: DocumentFormat) throws {
        if format.isBinary {
            let hexContent = try contentString(in: format)
            let data = try Data(compactHex: hexContent)
            try data.write(to: url, options: .atomic)
        } else {
            let content = try contentString(in: format)
            guard let data = content.data(using: .utf8) else {
                throw ConversionError.encodingError
            }
            try data.write(to: url, options: .atomic)
        }
        fileURL = url
        title = url.lastPathComponent
        isDirty = false
    }

    /// Produce the document's content serialized in `format`, reusing a pane's
    /// text verbatim if a pane already shows that format.
    func contentString(in format: DocumentFormat) throws -> String {
        if leftFormat == format { return leftText }
        if rightFormat == format { return rightText }
        return try ConversionEngine.convert(
            text(for: editingPane), from: self.format(for: editingPane), to: format
        )
    }

    /// Detect a document's format from its file extension, falling back to
    /// content sniffing for unknown/ambiguous extensions.
    static func detectFormat(for url: URL, content: String) -> DocumentFormat {
        DocumentFormat(fileExtension: url.pathExtension) ?? ConversionEngine.detectFormat(content)
    }

    // MARK: - Equatable & Hashable

    static func == (lhs: Document, rhs: Document) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    // MARK: - Private

    private func scheduleConversion(from source: Pane) {
        cancelDebounce()
        let workItem = DispatchWorkItem { [weak self] in
            self?.convert(from: source)
        }
        conversionDebounceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: workItem)
    }

    private func cancelDebounce() {
        conversionDebounceWorkItem?.cancel()
        conversionDebounceWorkItem = nil
    }

    private func updateProgrammatically(_ pane: Pane, _ text: String) {
        isUpdatingProgrammatically = true
        setTextRaw(pane, text)
        isUpdatingProgrammatically = false
    }
}
