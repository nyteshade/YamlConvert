import Foundation
import Yams

/// Format types supported by the converter
enum DocumentFormat: String, CaseIterable, Identifiable {
    case yaml = "YAML"
    case json = "JSON"

    var id: String { rawValue }
}

/// Errors that can occur during conversion
enum ConversionError: LocalizedError {
    case invalidYAML(String)
    case invalidJSON(String)
    case encodingError

    var errorDescription: String? {
        switch self {
        case .invalidYAML(let msg): return "YAML parsing error: \(msg)"
        case .invalidJSON(let msg): return "JSON parsing error: \(msg)"
        case .encodingError: return "Failed to encode document"
        }
    }
}

/// Core conversion engine — stateless conversion between YAML and JSON
enum ConversionEngine {

    /// Parse a YAML string into an Any representable value (Dictionary, Array, etc.)
    static func parseYAML(_ string: String) throws -> Any {
        guard !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return [String: String]()
        }
        let result = try Yams.load(yaml: string)
        guard let value = result else {
            throw ConversionError.invalidYAML("Empty or null YAML document")
        }
        // Walk the value and ensure it uses only JSON-compatible types
        return sanitizeForJSON(value)
    }

    /// Parse a JSON string into an Any value
    static func parseJSON(_ string: String) throws -> Any {
        guard let data = string.data(using: .utf8) else {
            throw ConversionError.encodingError
        }
        let obj = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        return obj
    }

    /// Convert an in-memory object to a pretty-printed JSON string
    static func toJSON(_ value: Any, pretty: Bool = true) throws -> String {
        guard JSONSerialization.isValidJSONObject(sanitizeForSerialization(value)) else {
            // If it's a string, quote it
            if let str = value as? String {
                let data = try JSONSerialization.data(withJSONObject: [str], options: [])
                var s = String(data: data, encoding: .utf8) ?? ""
                if let range = s.range(of: "[") {
                    s = String(s[range]).replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
                }
                return s.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            throw ConversionError.invalidJSON("Value is not a valid JSON object")
        }
        let options: JSONSerialization.WritingOptions = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        let data = try JSONSerialization.data(withJSONObject: sanitizeForSerialization(value), options: options)
        guard let str = String(data: data, encoding: .utf8) else {
            throw ConversionError.encodingError
        }
        return str
    }

    /// Convert an in-memory object to a pretty-printed YAML string
    static func toYAML(_ value: Any, pretty: Bool = true) throws -> String {
        let sanitized = sanitizeForJSON(value)
        let node = try toNode(sanitized)
        let yaml = try Yams.serialize(node: node, allowUnicode: true, sortKeys: pretty)
        return yaml
    }

    /// Convert YAML string to JSON string (pretty-printed)
    static func yamlToJSON(_ yaml: String) throws -> String {
        let value = try parseYAML(yaml)
        return try toJSON(value)
    }

    /// Convert JSON string to YAML string (pretty-printed)
    static func jsonToYAML(_ json: String) throws -> String {
        let value = try parseJSON(json)
        return try toYAML(value)
    }

    /// Attempt to detect the format of a string
    static func detectFormat(_ string: String) -> DocumentFormat {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .yaml }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") || trimmed.hasPrefix("\"") {
            return .json
        }
        // Try JSON parse first — if it succeeds, it's JSON
        if let data = trimmed.data(using: .utf8),
           (try? JSONSerialization.jsonObject(with: data, options: [])) != nil {
            return .json
        }
        return .yaml
    }

    // MARK: - Private helpers

    /// Convert an Any hierarchy to a Yams Node hierarchy
    private static func toNode(_ value: Any) throws -> Yams.Node {
        switch value {
        case let dict as [String: Any]:
            var mapping: [(Yams.Node, Yams.Node)] = []
            let sortedKeys = dict.keys.sorted()
            for key in sortedKeys {
                let keyNode = Yams.Node(key, .implicit)
                mapping.append((keyNode, try toNode(dict[key]!)))
            }
            return Yams.Node.mapping(Yams.Node.Mapping(mapping))

        case let array as [Any]:
            let nodes = try array.map { try toNode($0) }
            return Yams.Node.sequence(Yams.Node.Sequence(nodes))

        case let str as String:
            // Check if string needs quoting (looks like number, bool, null, or has special chars)
            let needsQuoting = str.isEmpty || looksLikeNonString(str)
            let style: Yams.Node.Scalar.Style = needsQuoting ? .singleQuoted : .any
            let node = Yams.Node(str, Yams.Tag(.str), style)
            return node

        case let num as NSNumber:
            // Distinguish integer vs double
            let type = String(cString: num.objCType)
            if type == "d" || type == "f" {
                return Yams.Node(num.doubleValue.description)
            }
            return Yams.Node(num.intValue.description)

        case let bool as Bool:
            return Yams.Node(bool.description)

        case is NSNull:
            return Yams.Node("null")

        default:
            return Yams.Node("\(value)")
        }
    }

    /// Ensure the value graph uses only Array / Dictionary / String / Number / Bool / NSNull
    private static func sanitizeForJSON(_ value: Any) -> Any {
        switch value {
        case let dict as [String: Any]:
            var out = [String: Any]()
            for (k, v) in dict {
                out[k] = sanitizeForJSON(v)
            }
            return out
        case let dict as [AnyHashable: Any]:
            var out = [String: Any]()
            for (k, v) in dict {
                out[String(describing: k)] = sanitizeForJSON(v)
            }
            return out
        case let array as [Any]:
            return array.map { sanitizeForJSON($0) }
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

    /// Check if a string could be confused with a YAML non-string type (number, bool, null)
    private static func looksLikeNonString(_ str: String) -> Bool {
        let lower = str.lowercased()
        // YAML booleans
        if ["true", "false", "yes", "no", "on", "off"].contains(lower) { return true }
        // YAML null
        if ["null", "~", ""].contains(lower) { return true }
        // Numbers (integers, floats, hex, octal, sexagesimal)
        if str.range(of: #"^[-+]?(\d+(\.\d+)?([eE][-+]?\d+)?|\.\d+([eE][-+]?\d+)?)$"#, options: .regularExpression) != nil {
            return true
        }
        // Strings with special YAML characters at start/end
        let specialStart: [Character] = ["{", "}", "[", "]", "&", "*", "!", "|", ">", "%", "#", "@", "`", ",", "\"", "'"]
        if let first = str.first, specialStart.contains(first) { return true }
        if str.contains(": ") || str.contains(" #") { return true }
        return false
    }

    /// Prepare a sanitized value for JSONSerialization
    private static func sanitizeForSerialization(_ value: Any) -> Any {
        switch value {
        case let dict as [String: Any]:
            var out = [String: Any]()
            for (k, v) in dict {
                out[k] = sanitizeForSerialization(v)
            }
            return out
        case let array as [Any]:
            return array.map { sanitizeForSerialization($0) }
        case let num as NSNumber:
            let type = String(cString: num.objCType)
            if type == "d" || type == "f" { return num.doubleValue }
            if type == "B" || type == "c" { return num.boolValue }
            return num.intValue
        default:
            return value
        }
    }
}
