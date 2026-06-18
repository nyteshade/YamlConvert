import XCTest
@testable import YAMLConvert

final class ConversionEngineTests: XCTestCase {

    // MARK: - YAML → JSON

    func testYAMLToJSON_BasicMapping() throws {
        let yaml = """
        name: Test
        version: "1.0"
        count: 42
        active: true
        """

        let json = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))

        let dict = parsed as! [String: Any]
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["version"] as? String, "1.0")
        XCTAssertEqual(dict["count"] as? Int, 42)
        XCTAssertEqual(dict["active"] as? Bool, true)
    }

    func testYAMLToJSON_Arrays() throws {
        let yaml = """
        items:
          - one
          - two
          - three
        """

        let json = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))

        let dict = parsed as! [String: Any]
        let items = dict["items"] as! [String]
        XCTAssertEqual(items, ["one", "two", "three"])
    }

    func testYAMLToJSON_NestedStructures() throws {
        let yaml = """
        server:
          host: localhost
          port: 8080
          ssl: true
          routes:
            - path: /api
              method: GET
            - path: /admin
              method: POST
        """

        let json = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))

        let dict = parsed as! [String: Any]
        let server = dict["server"] as! [String: Any]
        XCTAssertEqual(server["host"] as? String, "localhost")
        XCTAssertEqual(server["port"] as? Int, 8080)

        let routes = server["routes"] as! [[String: Any]]
        XCTAssertEqual(routes.count, 2)
        XCTAssertEqual(routes[0]["path"] as? String, "/api")
    }

    // MARK: - JSON → YAML

    func testJSONToYAML_BasicMapping() throws {
        let json = """
        {
          "name": "Test",
          "version": "1.0",
          "count": 42
        }
        """

        let yaml = try ConversionEngine.jsonToYAML(json)
        // Round-trip to verify correctness
        let reparsed = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(reparsed.utf8)) as! [String: Any]
        XCTAssertEqual(parsed["name"] as? String, "Test")
        XCTAssertEqual(parsed["version"] as? String, "1.0")
        XCTAssertEqual(parsed["count"] as? Int, 42)
    }

    func testJSONToYAML_Arrays() throws {
        let json = """
        {
          "tags": ["yaml", "json", "converter"]
        }
        """

        let yaml = try ConversionEngine.jsonToYAML(json)
        XCTAssertTrue(yaml.contains("tags:"))
        XCTAssertTrue(yaml.contains("yaml"))
        XCTAssertTrue(yaml.contains("json"))
    }

    // MARK: - Round-trip

    func testRoundTrip_YAMLtoJSONtoYAML() throws {
        let originalYAML = """
        name: TestApp
        version: "2.0"
        features:
          - logging
          - caching
        settings:
          timeout: 30
          retry: true
        """

        let json = try ConversionEngine.yamlToJSON(originalYAML)
        let roundTripped = try ConversionEngine.jsonToYAML(json)
        let finalJSON = try ConversionEngine.yamlToJSON(roundTripped)
        let parsed = try JSONSerialization.jsonObject(with: Data(finalJSON.utf8)) as! [String: Any]

        XCTAssertEqual(parsed["name"] as? String, "TestApp")
        XCTAssertEqual(parsed["version"] as? String, "2.0")
        XCTAssertEqual(parsed["features"] as? [String], ["logging", "caching"])
        let settings = parsed["settings"] as! [String: Any]
        XCTAssertEqual(settings["timeout"] as? Int, 30)
        XCTAssertEqual(settings["retry"] as? Bool, true)
    }

    func testRoundTrip_JSONtoYAMLtoJSON() throws {
        let originalJSON = """
        {
          "app": "Converter",
          "version": 1,
          "active": true
        }
        """

        let yaml = try ConversionEngine.jsonToYAML(originalJSON)
        let roundTripped = try ConversionEngine.yamlToJSON(yaml)

        let parsed = try JSONSerialization.jsonObject(with: Data(roundTripped.utf8))
        let dict = parsed as! [String: Any]
        XCTAssertEqual(dict["app"] as? String, "Converter")
        XCTAssertEqual(dict["version"] as? Int, 1)
        XCTAssertEqual(dict["active"] as? Bool, true)
    }

    // MARK: - Edge cases

    func testEmptyYAML() throws {
        let yaml = ""
        let json = try ConversionEngine.yamlToJSON(yaml)
        XCTAssertTrue(json.contains("{"))
    }

    func testYAMLWithComments() throws {
        let yaml = """
        # This is a comment
        name: Test
        # Another comment
        value: 42
        """

        let json = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let dict = parsed as! [String: Any]
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["value"] as? Int, 42)
    }

    func testJSONWithNull() throws {
        let json = """
        {
          "name": "Test",
          "optional": null
        }
        """

        let yaml = try ConversionEngine.jsonToYAML(json)
        XCTAssertTrue(yaml.contains("name: Test"))
        XCTAssertTrue(yaml.contains("null"))
    }

    func testYAMLNumbers() throws {
        let yaml = """
        int_val: 42
        float_val: 3.14
        neg_val: -17
        """

        let json = try ConversionEngine.yamlToJSON(yaml)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let dict = parsed as! [String: Any]
        XCTAssertEqual(dict["int_val"] as? Int, 42)
        XCTAssertEqual(dict["float_val"] as? Double, 3.14)
        XCTAssertEqual(dict["neg_val"] as? Int, -17)
    }

    // MARK: - Format detection

    func testDetectJSON() {
        XCTAssertEqual(ConversionEngine.detectFormat("{\"a\": 1}"), .json)
        XCTAssertEqual(ConversionEngine.detectFormat("[1, 2, 3]"), .json)
    }

    func testDetectYAML() {
        XCTAssertEqual(ConversionEngine.detectFormat("name: Test"), .yaml)
        XCTAssertEqual(ConversionEngine.detectFormat("items:\n  - one"), .yaml)
    }

    // MARK: - Pretty printing

    func testPrettyPrintJSON() throws {
        let compact = "{\"a\":1,\"b\":2}"
        let value = try ConversionEngine.parseJSON(compact)
        let pretty = try ConversionEngine.toJSON(value, pretty: true)
        XCTAssertTrue(pretty.contains("\n"))
        XCTAssertTrue(pretty.contains("  "))
    }

    func testPrettyPrintYAML() throws {
        let inline = "{a: 1, b: 2}"
        let value = try ConversionEngine.parseYAML(inline)
        let pretty = try ConversionEngine.toYAML(value, pretty: true)
        XCTAssertTrue(pretty.contains("a: 1"))
        XCTAssertTrue(pretty.contains("b: 2"))
    }
}
