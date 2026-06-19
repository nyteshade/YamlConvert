import XCTest
@testable import Transmute

/// Tests for `FormatDetector` — the paste/drop resolution logic. The contract:
/// an explicit pasteboard/drag UTI is trusted when its content parses; otherwise
/// the content is sniffed against all registered formats.
final class FormatDetectorTests: XCTestCase {

    // MARK: - UTI → format mapping

    func testFormat_ForJSONUTI() {
        XCTAssertEqual(FormatDetector.format(forTypeIdentifier: "public.json"), .json)
    }

    func testFormat_ForExtensionStyleUTI() {
        XCTAssertEqual(FormatDetector.format(forTypeIdentifier: "public.yaml"), .yaml)
        XCTAssertEqual(FormatDetector.format(forTypeIdentifier: "com.acme.config.toml"), .toml)
        XCTAssertEqual(FormatDetector.format(forTypeIdentifier: "com.acme.config.toon"), .toon)
    }

    func testFormat_GenericTextHasNoSignal() {
        XCTAssertNil(FormatDetector.format(forTypeIdentifier: "public.utf8-plain-text"))
        XCTAssertNil(FormatDetector.format(forTypeIdentifier: "public.plain-text"))
        XCTAssertNil(FormatDetector.format(forTypeIdentifier: "public.text"))
    }

    // MARK: - Content sniffing

    func testSniff_DistinguishesJSONFromYAML() {
        XCTAssertEqual(FormatDetector.sniff("{\"a\": 1}"), .json)
        XCTAssertEqual(FormatDetector.sniff("name: Test\ncount: 42"), .yaml)
    }

    func testSniff_RecognizesTOML() {
        // `key = value` / `[table]` is not valid YAML, so YAML can't steal it.
        XCTAssertEqual(FormatDetector.sniff("title = \"hi\"\n[owner]\nname = \"x\""), .toml)
    }

    func testSniff_AmbiguousTOONCedesToYAML() {
        // TOON overlaps YAML heavily; permissive YAML accepts most TOON as a
        // container, so content-sniffing alone resolves it to YAML. TOON is reached
        // via an explicit type/extension instead (see resolve test below).
        XCTAssertEqual(FormatDetector.sniff("users[2]{id,name}:\n  1,Alice\n  2,Bob"), .yaml)
    }

    func testResolve_ExplicitTOONTypeIsHonored() {
        // The source declares TOON, so trust it rather than letting YAML claim it.
        let toon = "users[2]{id,name}:\n  1,Alice\n  2,Bob"
        XCTAssertEqual(
            FormatDetector.resolve(text: toon, typeIdentifiers: ["com.acme.data.toon"]),
            .toon
        )
    }

    func testSniff_BareScalarIsNotADocument() {
        XCTAssertNil(FormatDetector.sniff("42"))
        XCTAssertNil(FormatDetector.sniff("just some words"))
    }

    func testSniff_EmptyIsNil() {
        XCTAssertNil(FormatDetector.sniff("   \n  "))
    }

    // MARK: - resolve (explicit type vs. sniff)

    func testResolve_ExplicitTypeWinsOverContent() {
        // Content is ambiguous JSON-looking text, but the source says it's JSON.
        let format = FormatDetector.resolve(text: "{\"a\": 1}", typeIdentifiers: ["public.json"])
        XCTAssertEqual(format, .json)
    }

    func testResolve_FallsBackToSniffForGenericType() {
        let format = FormatDetector.resolve(
            text: "name: Test\ncount: 42",
            typeIdentifiers: ["public.utf8-plain-text"]
        )
        XCTAssertEqual(format, .yaml)
    }

    func testResolve_ExplicitTypeThatDoesNotParseFallsBackToSniff() {
        // Source claims JSON, but the bytes are YAML — don't blindly trust; sniff.
        let format = FormatDetector.resolve(
            text: "name: Test\ncount: 42",
            typeIdentifiers: ["public.json"]
        )
        XCTAssertEqual(format, .yaml)
    }

    func testResolve_EmptyIsNil() {
        XCTAssertNil(FormatDetector.resolve(text: "  ", typeIdentifiers: ["public.json"]))
    }
}
