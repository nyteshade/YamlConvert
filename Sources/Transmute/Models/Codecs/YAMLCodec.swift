import Foundation
import Yams

/// YAML ↔ hub codec, backed by Yams.
struct YAMLCodec: FormatCodec {
    let format: DocumentFormat = .yaml

    func parse(_ string: String) throws -> Any {
        guard !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return [String: String]()
        }
        let result = try Yams.load(yaml: string)
        guard let value = result else {
            throw ConversionError.invalidYAML("Empty or null YAML document")
        }
        // Walk the value and ensure it uses only hub-compatible types.
        return Hub.sanitize(value)
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let sanitized = Hub.sanitize(value)
        let node = try toNode(sanitized)
        return try Yams.serialize(node: node, allowUnicode: true, sortKeys: pretty)
    }

    // MARK: - Private

    /// Convert a hub hierarchy to a Yams Node hierarchy.
    private func toNode(_ value: Any) throws -> Yams.Node {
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
            return Yams.Node(str, Yams.Tag(.str), style)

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

    /// Check if a string could be confused with a YAML non-string type (number, bool, null).
    private func looksLikeNonString(_ str: String) -> Bool {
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
}
