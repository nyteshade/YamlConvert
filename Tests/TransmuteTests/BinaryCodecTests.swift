import XCTest
@testable import Transmute

final class BinaryCodecTests: XCTestCase {

    // MARK: - MessagePack round-trip

    func testMessagePack_objectRoundTrip() throws {
        let input = ["name": "Alice", "age": 30, "active": true] as [String: Any]
        let hex = try ConversionEngine.serialize(input, as: .messagePack, pretty: false)
        XCTAssertFalse(hex.isEmpty)
        let back = try ConversionEngine.parse(hex, as: .messagePack) as! [String: Any]
        XCTAssertEqual(back["name"] as? String, "Alice")
        XCTAssertEqual(back["age"] as? Int, 30)
        XCTAssertEqual(back["active"] as? Bool, true)
    }

    func testMessagePack_arrayRoundTrip() throws {
        let input: [Any] = [1, "two", 3.0, false]
        let hex = try ConversionEngine.serialize(input, as: .messagePack, pretty: false)
        let back = try ConversionEngine.parse(hex, as: .messagePack) as! [Any]
        XCTAssertEqual(back.count, 4)
        XCTAssertEqual(back[1] as? String, "two")
    }

    func testMessagePack_nestedStructure() throws {
        let input: [String: Any] = ["items": [1, 2, 3], "meta": ["ok": true]]
        let hex = try ConversionEngine.serialize(input, as: .messagePack, pretty: false)
        let back = try ConversionEngine.parse(hex, as: .messagePack) as! [String: Any]
        let items = back["items"] as! [Any]
        XCTAssertEqual(items.count, 3)
    }

    func testMessagePack_emptyInput() throws {
        let result = try ConversionEngine.parse("", as: .messagePack)
        XCTAssertTrue((result as? [String: Any])?.isEmpty == true)
    }

    func testMessagePack_invalidHexThrows() {
        XCTAssertThrowsError(try ConversionEngine.parse("ZZZZ", as: .messagePack))
    }

    func testMessagePack_nullValues() throws {
        let input: [String: Any] = ["nothing": NSNull()]
        let hex = try ConversionEngine.serialize(input, as: .messagePack, pretty: false)
        let back = try ConversionEngine.parse(hex, as: .messagePack) as! [String: Any]
        XCTAssertTrue(back["nothing"] is NSNull)
    }

    // MARK: - CBOR round-trip

    func testCBOR_objectRoundTrip() throws {
        let input: [String: Any] = ["key": "value", "num": 42]
        let hex = try ConversionEngine.serialize(input, as: .cbor, pretty: false)
        XCTAssertFalse(hex.isEmpty)
        let back = try ConversionEngine.parse(hex, as: .cbor) as! [String: Any]
        XCTAssertEqual(back["key"] as? String, "value")
        XCTAssertEqual(back["num"] as? Int, 42)
    }

    func testCBOR_arrayRoundTrip() throws {
        let input: [Any] = ["a", "b", "c"]
        let hex = try ConversionEngine.serialize(input, as: .cbor, pretty: false)
        let back = try ConversionEngine.parse(hex, as: .cbor) as! [Any]
        XCTAssertEqual(back.count, 3)
        XCTAssertEqual(back[2] as? String, "c")
    }

    func testCBOR_emptyInput() throws {
        let result = try ConversionEngine.parse("", as: .cbor)
        XCTAssertTrue((result as? [String: Any])?.isEmpty == true)
    }

    // MARK: - Cross-format conversion through hub

    func testJSONToMessagePack() throws {
        let json = #"{"x": 1, "y": 2}"#
        let hex = try ConversionEngine.convert(json, from: .json, to: .messagePack)
        XCTAssertFalse(hex.isEmpty)
        // Round-trip back to JSON
        let backJSON = try ConversionEngine.convert(hex, from: .messagePack, to: .json)
        XCTAssertTrue(backJSON.contains("\"x\""))
    }

    func testMessagePackToYAML() throws {
        let json = #"{"greeting": "hello"}"#
        let hex = try ConversionEngine.convert(json, from: .json, to: .messagePack)
        let yaml = try ConversionEngine.convert(hex, from: .messagePack, to: .yaml)
        XCTAssertTrue(yaml.contains("greeting"))
        XCTAssertTrue(yaml.contains("hello"))
    }

    func testJSONToCBOR() throws {
        let json = #"{"enabled": true}"#
        let hex = try ConversionEngine.convert(json, from: .json, to: .cbor)
        XCTAssertFalse(hex.isEmpty)
        let backJSON = try ConversionEngine.convert(hex, from: .cbor, to: .json)
        XCTAssertTrue(backJSON.contains("enabled"))
    }

    // MARK: - Hex string format

    func testSerializeProducesLowercaseHex() throws {
        let input: [String: Any] = ["z": 0]
        let hex = try ConversionEngine.serialize(input, as: .messagePack, pretty: false)
        XCTAssertEqual(hex, hex.lowercased())
        XCTAssertTrue(hex.allSatisfy { $0.isHexDigit })
    }
}
