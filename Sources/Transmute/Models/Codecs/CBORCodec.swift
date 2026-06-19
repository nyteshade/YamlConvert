import Foundation
import SwiftCBOR

/// CBOR ↔ hub codec, backed by [SwiftCBOR](https://github.com/valpackett/SwiftCBOR).
///
/// The pane stores binary content as a compact lowercase hex string.
/// `parse` decodes hex → Data → CBOR → hub; `serialize` goes hub → CBOR → Data → hex.
/// The Codable bridge through `JSONValue` lets the real CBOR library handle all the
/// serialization — nothing is hand-rolled here.
struct CBORCodec: FormatCodec {
    let format: DocumentFormat = .cbor

    func parse(_ hexString: String) throws -> Any {
        let trimmed = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [String: Any]() }
        let data = try Data(compactHex: trimmed)
        do {
            let value = try CodableCBORDecoder().decode(JSONValue.self, from: data)
            return Hub.sanitize(value.hub)
        } catch {
            throw ConversionError.invalidCBOR(error.localizedDescription)
        }
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let sanitized = Hub.sanitize(value)
        do {
            let data = try CodableCBOREncoder().encode(JSONValue(hub: sanitized))
            return data.hexString
        } catch let err as ConversionError {
            throw err
        } catch {
            throw ConversionError.invalidCBOR(error.localizedDescription)
        }
    }
}
