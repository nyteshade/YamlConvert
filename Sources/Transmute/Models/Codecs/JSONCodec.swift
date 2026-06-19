import Foundation

/// JSON ↔ hub codec, backed by `JSONSerialization`.
struct JSONCodec: FormatCodec {
    let format: DocumentFormat = .json

    func parse(_ string: String) throws -> Any {
        guard let data = string.data(using: .utf8) else {
            throw ConversionError.encodingError
        }
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let normalized = sanitizeForSerialization(value)
        guard JSONSerialization.isValidJSONObject(normalized) else {
            // Top-level scalars aren't valid JSON objects for JSONSerialization;
            // handle a bare string by quoting it.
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
        let options: JSONSerialization.WritingOptions = pretty
            ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            : [.sortedKeys, .withoutEscapingSlashes]
        let data = try JSONSerialization.data(withJSONObject: normalized, options: options)
        guard let str = String(data: data, encoding: .utf8) else {
            throw ConversionError.encodingError
        }
        return str
    }

    // MARK: - Private

    /// Prepare a hub value for JSONSerialization (it rejects Swift `Bool` boxed as
    /// certain NSNumber subtypes inconsistently, so normalize numbers explicitly).
    private func sanitizeForSerialization(_ value: Any) -> Any {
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
