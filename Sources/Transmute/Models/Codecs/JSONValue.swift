import Foundation

/// A JSON-data-model value that is `Codable`, used as the bridge between the
/// untyped hub `Any` graph and packages whose only entry point is `Codable`.
///
/// TOON's `TOONEncoder`/`TOONDecoder` and TOMLKit's `TOMLEncoder`/`TOMLDecoder`
/// drive `Encodable`/`Decodable` values — they have no untyped value-tree API.
/// `JSONValue` lets those real packages do all the parsing and serialization
/// while we hand them, and recover, our hub representation. This is an *adapter*,
/// not a hand-rolled parser: no format syntax is implemented here.
indirect enum JSONValue: Codable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null

    // MARK: - Hub bridging

    /// Wrap a hub `Any` graph (Dictionary / Array / String / NSNumber / Bool / NSNull).
    init(hub value: Any) {
        switch value {
        case let v as JSONValue:
            self = v
        case let dict as [String: Any]:
            self = .object(dict.mapValues { JSONValue(hub: $0) })
        case let dict as [AnyHashable: Any]:
            var out = [String: JSONValue]()
            for (k, v) in dict { out[String(describing: k)] = JSONValue(hub: v) }
            self = .object(out)
        case let array as [Any]:
            self = .array(array.map { JSONValue(hub: $0) })
        case is NSNull:
            self = .null
        case let num as NSNumber:
            // Order matters: distinguish Bool / Double / Int by the boxed type.
            let type = String(cString: num.objCType)
            if type == "B" || type == "c" { self = .bool(num.boolValue) }
            else if type == "d" || type == "f" { self = .double(num.doubleValue) }
            else { self = .int(num.intValue) }
        case let b as Bool:
            self = .bool(b)
        case let i as Int:
            self = .int(i)
        case let d as Double:
            self = .double(d)
        case let s as String:
            self = .string(s)
        default:
            self = .string(String(describing: value))
        }
    }

    /// Unwrap to a hub `Any` graph using the Foundation types the pipeline expects.
    var hub: Any {
        switch self {
        case .object(let o): return o.mapValues { $0.hub }
        case .array(let a): return a.map { $0.hub }
        case .string(let s): return s
        case .int(let i): return i
        case .double(let d): return d
        case .bool(let b): return b
        case .null: return NSNull()
        }
    }

    // MARK: - Codable

    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: AnyKey.self) {
            var out = [String: JSONValue]()
            for key in keyed.allKeys {
                out[key.stringValue] = try keyed.decode(JSONValue.self, forKey: key)
            }
            self = .object(out)
            return
        }
        if var unkeyed = try? decoder.unkeyedContainer() {
            var arr = [JSONValue]()
            while !unkeyed.isAtEnd { arr.append(try unkeyed.decode(JSONValue.self)) }
            self = .array(arr)
            return
        }
        let single = try decoder.singleValueContainer()
        if single.decodeNil() { self = .null; return }
        if let b = try? single.decode(Bool.self) { self = .bool(b); return }
        if let i = try? single.decode(Int.self) { self = .int(i); return }
        if let d = try? single.decode(Double.self) { self = .double(d); return }
        if let s = try? single.decode(String.self) { self = .string(s); return }
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "Unsupported value in document")
        )
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .object(let o):
            var c = encoder.container(keyedBy: AnyKey.self)
            for (k, v) in o { try c.encode(v, forKey: AnyKey(k)) }
        case .array(let a):
            var c = encoder.unkeyedContainer()
            for v in a { try c.encode(v) }
        case .string(let s):
            var c = encoder.singleValueContainer(); try c.encode(s)
        case .int(let i):
            var c = encoder.singleValueContainer(); try c.encode(i)
        case .double(let d):
            var c = encoder.singleValueContainer(); try c.encode(d)
        case .bool(let b):
            var c = encoder.singleValueContainer(); try c.encode(b)
        case .null:
            var c = encoder.singleValueContainer(); try c.encodeNil()
        }
    }
}

/// Dynamic coding key so arbitrary object keys round-trip through Codable.
private struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ stringValue: String) { self.stringValue = stringValue }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
