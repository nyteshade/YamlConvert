import Foundation
import ToonFormat

/// TOON ↔ hub codec, backed by [toon-swift](https://github.com/toon-format/toon-swift)
/// (product `ToonFormat`).
///
/// `TOONEncoder`/`TOONDecoder` only speak `Codable`, so the hub graph is bridged
/// through `JSONValue`. The package implements all TOON syntax — token-oriented
/// indentation and tabular arrays; nothing is hand-rolled here.
struct TOONCodec: FormatCodec {
    let format: DocumentFormat = .toon

    func parse(_ string: String) throws -> Any {
        if string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [String: Any]()
        }
        guard let data = string.data(using: .utf8) else {
            throw ConversionError.encodingError
        }
        do {
            let value = try TOONDecoder().decode(JSONValue.self, from: data)
            return Hub.sanitize(value.hub)
        } catch {
            throw ConversionError.invalidTOON(error.localizedDescription)
        }
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let sanitized = Hub.sanitize(value)
        do {
            let data = try TOONEncoder().encode(JSONValue(hub: sanitized))
            guard let str = String(data: data, encoding: .utf8) else {
                throw ConversionError.encodingError
            }
            return str
        } catch let error as ConversionError {
            throw error
        } catch {
            throw ConversionError.invalidTOON(error.localizedDescription)
        }
    }
}
