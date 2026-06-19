import Foundation

/// Format types supported by the converter.
///
/// Each case must have a corresponding `FormatCodec` registered in `FormatRegistry`.
enum DocumentFormat: String, CaseIterable, Identifiable {
    case yaml = "YAML"
    case json = "JSON"
    case toml = "TOML"
    case toon = "TOON"
    case messagePack = "MessagePack"
    case cbor = "CBOR"

    var id: String { rawValue }

    /// True for binary formats whose pane content is a hex string, not human-readable text.
    var isBinary: Bool {
        switch self {
        case .messagePack, .cbor: return true
        default: return false
        }
    }

    /// File extensions (lowercased, no dot) conventionally used for this format.
    var fileExtensions: [String] {
        switch self {
        case .yaml: return ["yaml", "yml"]
        case .json: return ["json"]
        case .toml: return ["toml"]
        case .toon: return ["toon"]
        case .messagePack: return ["msgpack", "mp"]
        case .cbor: return ["cbor"]
        }
    }

    /// Resolve a format from a file extension (with or without a leading dot).
    init?(fileExtension ext: String) {
        let lower = ext.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard let match = DocumentFormat.allCases.first(where: { $0.fileExtensions.contains(lower) }) else {
            return nil
        }
        self = match
    }
}

/// Errors that can occur during conversion.
enum ConversionError: LocalizedError {
    case invalidYAML(String)
    case invalidJSON(String)
    case invalidTOML(String)
    case invalidTOON(String)
    case invalidMessagePack(String)
    case invalidCBOR(String)
    case encodingError
    case unsupportedFormat(DocumentFormat)

    var errorDescription: String? {
        switch self {
        case .invalidYAML(let msg): return "YAML parsing error: \(msg)"
        case .invalidJSON(let msg): return "JSON parsing error: \(msg)"
        case .invalidTOML(let msg): return "TOML parsing error: \(msg)"
        case .invalidTOON(let msg): return "TOON parsing error: \(msg)"
        case .invalidMessagePack(let msg): return "MessagePack parsing error: \(msg)"
        case .invalidCBOR(let msg): return "CBOR parsing error: \(msg)"
        case .encodingError: return "Failed to encode document"
        case .unsupportedFormat(let fmt): return "No codec registered for \(fmt.rawValue)"
        }
    }
}

/// A codec translates between a single textual format and the common in-memory
/// "hub" representation — a Foundation `Any` graph composed only of
/// `Dictionary`/`Array`/`String`/`NSNumber`/`Bool`/`NSNull`.
///
/// Conversion is hub-and-spoke: every format parses *into* the hub and serializes
/// *out of* it, so adding a new format is an additive change (write a codec, register
/// it) rather than an N² explosion of pairwise converters.
protocol FormatCodec {
    /// The format this codec handles.
    var format: DocumentFormat { get }

    /// Parse text into the common hub representation.
    func parse(_ string: String) throws -> Any

    /// Serialize a hub value back to text.
    /// - Parameter pretty: when true, produce human-friendly output (indentation,
    ///   sorted keys); when false, prefer compact output where the format supports it.
    func serialize(_ value: Any, pretty: Bool) throws -> String
}

/// Central lookup of codecs by `DocumentFormat`.
///
/// This is the single place to register a new format. Everything else in the app
/// goes through `ConversionEngine`, which resolves codecs here.
enum FormatRegistry {
    /// All registered codecs, keyed by their format.
    static let codecs: [DocumentFormat: FormatCodec] = [
        .yaml: YAMLCodec(),
        .json: JSONCodec(),
        .toml: TOMLCodec(),
        .toon: TOONCodec(),
        .messagePack: MessagePackCodec(),
        .cbor: CBORCodec(),
    ]

    /// Resolve the codec for a format, or throw if none is registered.
    static func codec(for format: DocumentFormat) throws -> FormatCodec {
        guard let codec = codecs[format] else {
            throw ConversionError.unsupportedFormat(format)
        }
        return codec
    }
}

/// Shared hub utilities used by codecs to normalize arbitrary parser output into
/// the canonical hub graph.
enum Hub {
    /// Ensure the value graph uses only Array / Dictionary / String / Number / Bool / NSNull.
    ///
    /// Parsers (Yams, and future TOML/TOON decoders) can hand back richer types —
    /// `Date`, `Data`, `URL`, `[AnyHashable: Any]`, platform number wrappers — that
    /// the rest of the pipeline doesn't understand. This collapses them to hub types.
    static func sanitize(_ value: Any) -> Any {
        switch value {
        case let dict as [String: Any]:
            var out = [String: Any]()
            for (k, v) in dict {
                out[k] = sanitize(v)
            }
            return out
        case let dict as [AnyHashable: Any]:
            var out = [String: Any]()
            for (k, v) in dict {
                out[String(describing: k)] = sanitize(v)
            }
            return out
        case let array as [Any]:
            return array.map { sanitize($0) }
        case let num as NSNumber:
            // Convert to proper Swift numeric type
            let type = String(cString: num.objCType)
            if type == "d" || type == "f" { return num.doubleValue }
            if type == "B" || type == "c" { return num.boolValue }
            return num.intValue
        case let timestamp as Date:
            return ISO8601DateFormatter().string(from: timestamp)
        case let data as Data:
            return data.base64EncodedString()
        case let url as URL:
            return url.absoluteString
        default:
            return value
        }
    }
}
