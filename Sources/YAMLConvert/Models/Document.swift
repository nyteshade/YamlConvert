import Foundation
import SwiftUI

/// Represents a single open document tab
class Document: Identifiable, ObservableObject, Equatable, Hashable {
    let id = UUID()

    @Published var yamlText: String = ""
    @Published var jsonText: String = ""
    @Published var activeFormat: DocumentFormat = .yaml
    @Published var fileURL: URL?
    @Published var isDirty: Bool = false
    @Published var title: String = "Untitled"
    @Published var lastError: String?

    /// Which pane is actively being edited by the user
    @Published var editingPane: DocumentFormat = .yaml

    /// Whether auto-conversion is enabled
    @Published var autoConvert: Bool = true

    /// True if this document was populated from pasteboard
    @Published var fromPasteboard: Bool = false

    /// Show a brief overlay to let user know content came from pasteboard
    @Published var showPasteboardNotice: Bool = false

    /// Pane visibility toggles
    @Published var showYAMLPane: Bool = true
    @Published var showJSONPane: Bool = true

    private var isUpdatingProgrammatically = false
    private var conversionDebounceWorkItem: DispatchWorkItem?

    init(title: String = "Untitled", yamlText: String = "", jsonText: String = "", fileURL: URL? = nil) {
        self.title = title
        self.yamlText = yamlText
        self.jsonText = jsonText
        self.fileURL = fileURL
        self.activeFormat = .yaml
        self.editingPane = .yaml
    }

    /// Call when the user types in the YAML editor
    func yamlDidChange(_ newText: String) {
        guard !isUpdatingProgrammatically else { return }
        editingPane = .yaml
        isDirty = true
        yamlText = newText
        if autoConvert {
            scheduleConversion(from: .yaml)
        }
    }

    /// Call when the user types in the JSON editor
    func jsonDidChange(_ newText: String) {
        guard !isUpdatingProgrammatically else { return }
        editingPane = .json
        isDirty = true
        jsonText = newText
        if autoConvert {
            scheduleConversion(from: .json)
        }
    }

    /// Manually trigger a conversion in the specified direction
    func convert(from source: DocumentFormat) {
        cancelDebounce()
        do {
            switch source {
            case .yaml:
                let json = try ConversionEngine.yamlToJSON(yamlText)
                updateJSONProgrammatically(json)
                lastError = nil
            case .json:
                let yaml = try ConversionEngine.jsonToYAML(jsonText)
                updateYAMLProgrammatically(yaml)
                lastError = nil
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Pretty-print the currently active pane
    func prettyPrint() {
        let source = editingPane
        do {
            switch source {
            case .yaml:
                let value = try ConversionEngine.parseYAML(yamlText)
                let pretty = try ConversionEngine.toYAML(value, pretty: true)
                yamlText = pretty
                if autoConvert {
                    let json = try ConversionEngine.toJSON(value)
                    updateJSONProgrammatically(json)
                }
                lastError = nil
            case .json:
                let value = try ConversionEngine.parseJSON(jsonText)
                let pretty = try ConversionEngine.toJSON(value, pretty: true)
                jsonText = pretty
                if autoConvert {
                    let yaml = try ConversionEngine.toYAML(value)
                    updateYAMLProgrammatically(yaml)
                }
                lastError = nil
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Load content from a file
    func load(from url: URL) throws {
        let data = try Data(contentsOf: url)
        guard let string = String(data: data, encoding: .utf8) else {
            throw ConversionError.encodingError
        }
        let format = ConversionEngine.detectFormat(string)
        fileURL = url
        title = url.lastPathComponent
        isDirty = false
        activeFormat = format
        editingPane = format

        switch format {
        case .yaml:
            yamlText = string
            if autoConvert {
                let json = try ConversionEngine.yamlToJSON(string)
                jsonText = json
            }
        case .json:
            jsonText = string
            if autoConvert {
                let yaml = try ConversionEngine.jsonToYAML(string)
                yamlText = yaml
            }
        }
    }

    /// Save current content to disk
    func save(to url: URL, format: DocumentFormat) throws {
        let content: String
        switch format {
        case .yaml: content = yamlText
        case .json: content = jsonText
        }
        guard let data = content.data(using: .utf8) else {
            throw ConversionError.encodingError
        }
        try data.write(to: url, options: .atomic)
        fileURL = url
        title = url.lastPathComponent
        isDirty = false
        activeFormat = format
    }

    // MARK: - Equatable & Hashable
    static func == (lhs: Document, rhs: Document) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    // MARK: - Private
    private func scheduleConversion(from source: DocumentFormat) {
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

    private func updateJSONProgrammatically(_ text: String) {
        isUpdatingProgrammatically = true
        jsonText = text
        isUpdatingProgrammatically = false
    }

    private func updateYAMLProgrammatically(_ text: String) {
        isUpdatingProgrammatically = true
        yamlText = text
        isUpdatingProgrammatically = false
    }
}
