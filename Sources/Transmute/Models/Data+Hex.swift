import Foundation

extension Data {
    /// Initialize from a hex string, stripping any whitespace between bytes.
    /// Accepts both compact (`"82a36b"`) and spaced (`"82 a3 6b"`) forms.
    init(compactHex hexString: String) throws {
        let cleaned = hexString
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
        guard cleaned.count % 2 == 0 else {
            throw ConversionError.encodingError
        }
        var result = Data(capacity: cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else {
                throw ConversionError.encodingError
            }
            result.append(byte)
            index = next
        }
        self = result
    }

    /// Compact lowercase hex string with no separators.
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }

    /// xxd-style hex dump: offset | 16 bytes split at 8 | ASCII sidebar.
    var hexDump: String {
        let bytes = [UInt8](self)
        guard !bytes.isEmpty else { return "(empty)" }
        var lines: [String] = []
        for offset in stride(from: 0, to: bytes.count, by: 16) {
            let end = Swift.min(offset + 16, bytes.count)
            let chunk = Array(bytes[offset..<end])

            let offsetStr = String(format: "%06x:", offset)

            let slots = (0..<16).map { i -> String in
                i < chunk.count ? String(format: "%02x", chunk[i]) : "  "
            }
            let left  = slots[0..<8].joined(separator: " ")
            let right = slots[8..<16].joined(separator: " ")
            let hexStr = "\(left)  \(right)"

            let ascii = String(chunk.map { b -> Character in
                (b >= 32 && b < 127) ? Character(UnicodeScalar(b)) : "."
            })
            lines.append("\(offsetStr)  \(hexStr)  |\(ascii)|")
        }
        return lines.joined(separator: "\n")
    }
}
