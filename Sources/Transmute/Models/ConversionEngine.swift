import Foundation

/// Core conversion engine — stateless, hub-and-spoke conversion between any two
/// registered formats.
///
/// Every conversion is: `parse(source) -> hub Any -> serialize(target)`. Formats
/// plug in via `FormatCodec` and `FormatRegistry`; this type only orchestrates.
enum ConversionEngine {

    // MARK: - Generic hub API

    /// Parse text in the given format into the common hub representation.
    static func parse(_ string: String, as format: DocumentFormat) throws -> Any {
        try FormatRegistry.codec(for: format).parse(string)
    }

    /// Serialize a hub value to text in the given format.
    static func serialize(_ value: Any, as format: DocumentFormat, pretty: Bool = true) throws -> String {
        try FormatRegistry.codec(for: format).serialize(value, pretty: pretty)
    }

    /// Convert text from one format to another through the hub.
    static func convert(_ string: String, from source: DocumentFormat, to target: DocumentFormat, pretty: Bool = true) throws -> String {
        let value = try parse(string, as: source)
        return try serialize(value, as: target, pretty: pretty)
    }

    // MARK: - Format detection

    /// Attempt to detect the format of a string.
    ///
    /// A known file extension wins outright (it's authoritative for TOML/TOON,
    /// which are hard to tell apart from YAML by content alone). Otherwise fall
    /// back to a content sniff across all registered formats, defaulting to YAML.
    static func detectFormat(_ string: String, fileExtension: String? = nil) -> DocumentFormat {
        if let ext = fileExtension, let format = DocumentFormat(fileExtension: ext) {
            return format
        }
        return FormatDetector.sniff(string) ?? .yaml
    }

    // MARK: - Backward-compatible convenience API
    //
    // These thin wrappers preserve the original two-format call sites. New code
    // should prefer the generic `parse`/`serialize`/`convert` above.

    static func parseYAML(_ string: String) throws -> Any { try parse(string, as: .yaml) }

    static func parseJSON(_ string: String) throws -> Any { try parse(string, as: .json) }

    static func toJSON(_ value: Any, pretty: Bool = true) throws -> String {
        try serialize(value, as: .json, pretty: pretty)
    }

    static func toYAML(_ value: Any, pretty: Bool = true) throws -> String {
        try serialize(value, as: .yaml, pretty: pretty)
    }

    static func yamlToJSON(_ yaml: String) throws -> String { try convert(yaml, from: .yaml, to: .json) }

    static func jsonToYAML(_ json: String) throws -> String { try convert(json, from: .json, to: .yaml) }
}
