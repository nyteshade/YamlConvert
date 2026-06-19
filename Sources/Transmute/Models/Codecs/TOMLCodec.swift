import Foundation
import TOMLKit

/// TOML ↔ hub codec, backed by [TOMLKit](https://github.com/LebJe/TOMLKit) (toml++).
///
/// Parsing goes TOML → `TOMLTable` → JSON (TOMLKit's own conversion, which flattens
/// TOML-native dates/times to strings) → hub. Serialization goes hub → `JSONValue`
/// → `TOMLEncoder`, which emits TOML text. All format syntax is handled by TOMLKit.
struct TOMLCodec: FormatCodec {
    let format: DocumentFormat = .toml

    func parse(_ string: String) throws -> Any {
        if string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [String: Any]()
        }
        let table: TOMLTable
        do {
            table = try TOMLTable(string: string)
        } catch {
            throw ConversionError.invalidTOML(error.localizedDescription)
        }
        let json = table.convert(to: .json)
        guard let data = json.data(using: .utf8) else {
            throw ConversionError.encodingError
        }
        let value = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        return Hub.sanitize(value)
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let sanitized = Hub.sanitize(value)
        // TOML has no representation for a top-level array or scalar — the root
        // must be a table. Fail with a clear message rather than emitting garbage.
        guard sanitized is [String: Any] else {
            throw ConversionError.invalidTOML(
                "TOML requires a key/value table at the top level; this document's root is a \(Self.rootTypeName(sanitized))."
            )
        }
        do {
            let toml: String = try TOMLEncoder().encode(JSONValue(hub: sanitized))
            return toml
        } catch {
            throw ConversionError.invalidTOML(error.localizedDescription)
        }
    }

    // MARK: - Private

    private static func rootTypeName(_ value: Any) -> String {
        switch value {
        case is [Any]: return "list"
        case is String: return "string"
        case is NSNull: return "null"
        case is NSNumber: return "number"
        default: return "scalar"
        }
    }
}
