import Foundation
import UniformTypeIdentifiers

/// Resolves which `DocumentFormat` a chunk of pasted or dropped text is.
///
/// The rule, per the product's design: **trust an explicit type when the source
/// provides one.** Pasteboards and drag-drop `NSItemProvider`s advertise the UTIs
/// they carry; if one of those maps to a concrete format (e.g. `public.json`),
/// honor it and skip content sniffing entirely. Only when the source offers
/// nothing more specific than generic plain text do we fall back to parsing the
/// content against each format to see what sticks.
enum FormatDetector {

    /// Content-sniff priority, least-greedy first. JSON is the strictest subset, so
    /// it's tried before YAML (which would otherwise accept JSON). TOML's `key = value`
    /// / `[table]` grammar collides little with the others. TOON overlaps YAML heavily,
    /// so it's last — it only claims input that YAML rejects (e.g. tabular arrays).
    static let sniffOrder: [DocumentFormat] = [.json, .toml, .yaml, .toon]

    /// Generic text/data UTIs that carry no format signal — seeing only these means
    /// "this is just text," so we must sniff the content.
    private static let genericTypeIdentifiers: Set<String> = [
        "public.utf8-plain-text",
        "public.utf16-plain-text",
        "public.utf16-external-plain-text",
        "public.plain-text",
        "public.text",
        "public.content",
        "public.data",
        "public.item",
        "NSStringPboardType",
    ]

    /// Full resolution: an explicit type wins if its content actually parses;
    /// otherwise fall back to content sniffing. Returns nil if the text is empty
    /// or matches no format.
    static func resolve(text: String, typeIdentifiers: [String]) -> DocumentFormat? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let explicit = explicitFormat(in: typeIdentifiers),
           (try? ConversionEngine.parse(trimmed, as: explicit)) != nil {
            return explicit
        }
        return sniff(trimmed)
    }

    /// First concrete format among the advertised type identifiers, ignoring the
    /// generic text/data UTIs.
    static func explicitFormat(in identifiers: [String]) -> DocumentFormat? {
        for id in identifiers {
            if let format = format(forTypeIdentifier: id) { return format }
        }
        return nil
    }

    /// Map a single UTI string to a concrete format, or nil for generic/unknown types.
    static func format(forTypeIdentifier id: String) -> DocumentFormat? {
        if genericTypeIdentifiers.contains(id) { return nil }

        if let type = UTType(id) {
            // JSON has a first-class system UTI.
            if type.conforms(to: .json) { return .json }
            // Otherwise let the type's preferred extension name the format.
            if let ext = type.preferredFilenameExtension,
               let format = DocumentFormat(fileExtension: ext) {
                return format
            }
        }

        // Heuristic on the identifier itself for types the system doesn't know
        // (e.g. "public.yaml", or an app-declared "com.acme.config.toml").
        let lower = id.lowercased()
        for format in DocumentFormat.allCases {
            for ext in format.fileExtensions where lower == "public.\(ext)" || lower.hasSuffix(".\(ext)") {
                return format
            }
        }
        return nil
    }

    /// Content sniff: parse the text against `sniffOrder` and return the first format
    /// that yields a structured value (object/array). A bare scalar is not treated
    /// as a document.
    static func sniff(_ text: String) -> DocumentFormat? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return sniffOrder.first { parsesAsContainer(trimmed, as: $0) }
    }

    /// True if `text` parses in `format` to a mapping or sequence (not a lone scalar).
    private static func parsesAsContainer(_ text: String, as format: DocumentFormat) -> Bool {
        guard let value = try? ConversionEngine.parse(text, as: format) else { return false }
        return value is [String: Any] || value is [Any] || value is [AnyHashable: Any]
    }
}
