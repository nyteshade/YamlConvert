import Foundation
import MessagePack

/// MessagePack ↔ hub codec, backed by [MessagePack.swift](https://github.com/a2/MessagePack.swift).
///
/// The pane stores binary content as a compact lowercase hex string.
/// `parse` decodes hex → Data → MessagePackValue → hub.
/// `serialize` goes hub → MessagePackValue → Data → hex.
struct MessagePackCodec: FormatCodec {
    let format: DocumentFormat = .messagePack

    func parse(_ hexString: String) throws -> Any {
        let trimmed = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [String: Any]() }
        let data = try Data(compactHex: trimmed)
        do {
            let value = try unpackFirst(data)
            return Hub.sanitize(messagePackToHub(value))
        } catch {
            throw ConversionError.invalidMessagePack(error.localizedDescription)
        }
    }

    func serialize(_ value: Any, pretty: Bool) throws -> String {
        let sanitized = Hub.sanitize(value)
        do {
            let mpValue = try hubToMessagePack(sanitized)
            return pack(mpValue).hexString
        } catch let err as ConversionError {
            throw err
        } catch {
            throw ConversionError.invalidMessagePack(error.localizedDescription)
        }
    }

    // MARK: - MessagePackValue → hub

    private func messagePackToHub(_ value: MessagePackValue) -> Any {
        switch value {
        case .nil:             return NSNull()
        case .bool(let b):    return b
        case .int(let i):     return Int(clamping: i)
        case .uint(let u):    return Int(clamping: u)
        case .float(let f):   return Double(f)
        case .double(let d):  return d
        case .string(let s):  return s
        case .binary(let d):  return d.base64EncodedString()
        case .extended:       return NSNull()
        case .array(let a):   return a.map { messagePackToHub($0) }
        case .map(let m):
            var out = [String: Any]()
            for (k, v) in m { out[mpKeyString(k)] = messagePackToHub(v) }
            return out
        }
    }

    private func mpKeyString(_ v: MessagePackValue) -> String {
        switch v {
        case .string(let s): return s
        case .int(let i):    return String(i)
        case .uint(let u):   return String(u)
        default:             return v.description
        }
    }

    // MARK: - Hub → MessagePackValue

    private func hubToMessagePack(_ value: Any) throws -> MessagePackValue {
        switch value {
        case is NSNull:         return .nil
        case let b as Bool:     return .bool(b)
        case let i as Int:      return .int(Int64(i))
        case let d as Double:   return .double(d)
        case let s as String:   return .string(s)
        case let a as [Any]:
            return .array(try a.map { try hubToMessagePack($0) })
        case let m as [String: Any]:
            var out = [MessagePackValue: MessagePackValue]()
            for (k, v) in m { out[.string(k)] = try hubToMessagePack(v) }
            return .map(out)
        default:
            throw ConversionError.invalidMessagePack("Unsupported value type: \(type(of: value))")
        }
    }
}
