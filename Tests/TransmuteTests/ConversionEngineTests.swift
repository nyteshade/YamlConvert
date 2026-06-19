import XCTest
@testable import Transmute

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

    // MARK: - Generic codec API

    func testRegistryHasCodecForEveryFormat() throws {
        for format in DocumentFormat.allCases {
            let codec = try FormatRegistry.codec(for: format)
            XCTAssertEqual(codec.format, format)
        }
    }

    func testGenericConvert_YAMLToJSON() throws {
        let yaml = "name: Test\ncount: 42"
        let json = try ConversionEngine.convert(yaml, from: .yaml, to: .json)
        let dict = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["count"] as? Int, 42)
    }

    func testGenericConvert_SameFormatRoundTrips() throws {
        let json = "{\"a\":1,\"b\":2}"
        let out = try ConversionEngine.convert(json, from: .json, to: .json)
        let dict = try JSONSerialization.jsonObject(with: Data(out.utf8)) as! [String: Any]
        XCTAssertEqual(dict["a"] as? Int, 1)
        XCTAssertEqual(dict["b"] as? Int, 2)
    }

    func testGenericParseSerialize_MatchesConvenienceShims() throws {
        let yaml = "name: Test\nitems:\n  - one\n  - two"
        let viaGeneric = try ConversionEngine.serialize(
            ConversionEngine.parse(yaml, as: .yaml), as: .json
        )
        let viaShim = try ConversionEngine.yamlToJSON(yaml)
        XCTAssertEqual(viaGeneric, viaShim)
    }

    // MARK: - TOML (backed by TOMLKit / toml++)

    private func jsonDict(_ s: String) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any]
    }

    func testTOMLToJSON_BasicTypes() throws {
        let toml = """
        name = "Test"
        count = 42
        pi = 3.14
        active = true
        """
        let json = try ConversionEngine.convert(toml, from: .toml, to: .json)
        let dict = try jsonDict(json)
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["count"] as? Int, 42)
        XCTAssertEqual(dict["pi"] as? Double, 3.14)
        XCTAssertEqual(dict["active"] as? Bool, true)
    }

    func testTOMLToJSON_TableAndArray() throws {
        let toml = """
        title = "Demo"

        [server]
        host = "localhost"
        port = 8080
        tags = ["a", "b", "c"]
        """
        let dict = try jsonDict(try ConversionEngine.convert(toml, from: .toml, to: .json))
        let server = dict["server"] as! [String: Any]
        XCTAssertEqual(server["host"] as? String, "localhost")
        XCTAssertEqual(server["port"] as? Int, 8080)
        XCTAssertEqual(server["tags"] as? [String], ["a", "b", "c"])
    }

    func testJSONToTOML_RoundTripsValues() throws {
        let json = """
        {"name":"Test","count":42,"nested":{"a":1,"b":true}}
        """
        let toml = try ConversionEngine.convert(json, from: .json, to: .toml)
        // Recover via the real parser and compare values (not exact text).
        let dict = try jsonDict(try ConversionEngine.convert(toml, from: .toml, to: .json))
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["count"] as? Int, 42)
        let nested = dict["nested"] as! [String: Any]
        XCTAssertEqual(nested["a"] as? Int, 1)
        XCTAssertEqual(nested["b"] as? Bool, true)
    }

    func testTOML_RejectsTopLevelArray() throws {
        // TOML has no representation for a non-table root; this must fail loudly.
        XCTAssertThrowsError(try ConversionEngine.convert("[1, 2, 3]", from: .json, to: .toml))
    }

    /// A half-typed table header (what live conversion sees on nearly every keystroke
    /// in a TOML pane) must surface as a *catchable* error, not a toml++ assert/abort.
    /// Requires the suite to be built with -Xcc -DNDEBUG (see build-app.sh); without it
    /// toml++'s TOML_ASSERT fires and abort()s the process before this can catch.
    func testTOML_MalformedHeaderThrowsRatherThanAborts() throws {
        for partial in ["[", "[ ", "[=", "[server", "key =", "= 1"] {
            XCTAssertThrowsError(
                try ConversionEngine.parse(partial, as: .toml),
                "Expected malformed TOML \(partial.debugDescription) to throw"
            )
        }
    }

    func testYAMLToTOML_CrossFormat() throws {
        let yaml = """
        service: api
        replicas: 3
        env:
          region: us-east
        """
        let toml = try ConversionEngine.convert(yaml, from: .yaml, to: .toml)
        let dict = try jsonDict(try ConversionEngine.convert(toml, from: .toml, to: .json))
        XCTAssertEqual(dict["service"] as? String, "api")
        XCTAssertEqual(dict["replicas"] as? Int, 3)
        XCTAssertEqual((dict["env"] as! [String: Any])["region"] as? String, "us-east")
    }

    // MARK: - TOON (backed by toon-swift / ToonFormat)

    func testJSONToTOON_RoundTripsScalars() throws {
        let json = """
        {"name":"Test","count":42,"active":true,"pi":3.14}
        """
        let toon = try ConversionEngine.convert(json, from: .json, to: .toon)
        let dict = try jsonDict(try ConversionEngine.convert(toon, from: .toon, to: .json))
        XCTAssertEqual(dict["name"] as? String, "Test")
        XCTAssertEqual(dict["count"] as? Int, 42)
        XCTAssertEqual(dict["active"] as? Bool, true)
        XCTAssertEqual(dict["pi"] as? Double, 3.14)
    }

    func testJSONToTOON_UniformArrayRoundTrips() throws {
        // Uniform arrays of objects are TOON's tabular sweet spot.
        let json = """
        {"users":[{"id":1,"name":"Ann"},{"id":2,"name":"Bob"}]}
        """
        let toon = try ConversionEngine.convert(json, from: .json, to: .toon)
        let dict = try jsonDict(try ConversionEngine.convert(toon, from: .toon, to: .json))
        let users = dict["users"] as! [[String: Any]]
        XCTAssertEqual(users.count, 2)
        XCTAssertEqual(users[0]["id"] as? Int, 1)
        XCTAssertEqual(users[0]["name"] as? String, "Ann")
        XCTAssertEqual(users[1]["name"] as? String, "Bob")
    }

    func testTOMLToTOON_CrossFormat() throws {
        // n-to-n: neither side touches YAML or JSON directly.
        let toml = """
        [app]
        name = "Converter"
        version = 2
        """
        let toon = try ConversionEngine.convert(toml, from: .toml, to: .toon)
        let dict = try jsonDict(try ConversionEngine.convert(toon, from: .toon, to: .json))
        let app = dict["app"] as! [String: Any]
        XCTAssertEqual(app["name"] as? String, "Converter")
        XCTAssertEqual(app["version"] as? Int, 2)
    }

    func testEveryFormatRoundTripsThroughHub() throws {
        // Object-rooted payload should survive a trip through every format that
        // can represent it, in both directions.
        let json = """
        {"k":"v","n":7,"list":["x","y"],"obj":{"deep":true}}
        """
        for format in DocumentFormat.allCases {
            let encoded = try ConversionEngine.convert(json, from: .json, to: format)
            let back = try jsonDict(try ConversionEngine.convert(encoded, from: format, to: .json))
            XCTAssertEqual(back["k"] as? String, "v", "format \(format.rawValue)")
            XCTAssertEqual(back["n"] as? Int, 7, "format \(format.rawValue)")
            XCTAssertEqual(back["list"] as? [String], ["x", "y"], "format \(format.rawValue)")
            XCTAssertEqual((back["obj"] as! [String: Any])["deep"] as? Bool, true, "format \(format.rawValue)")
        }
    }
}
