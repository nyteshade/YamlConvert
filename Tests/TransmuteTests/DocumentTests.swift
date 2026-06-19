import XCTest
@testable import Transmute

/// Tests for the pane-keyed Document model — the n-to-n conversion behavior that
/// drives the two-pane UI. Conversion correctness itself lives in
/// `ConversionEngineTests`; these pin the pane placement / re-derivation logic.
final class DocumentTests: XCTestCase {

    // MARK: - setSource

    func testSetSource_PlacesYAMLInMatchingPaneAndDerivesOpposite() {
        let doc = Document() // left = YAML, right = JSON
        doc.setSource("name: Test\ncount: 42", format: .yaml)

        XCTAssertEqual(doc.editingPane, .left)
        XCTAssertEqual(doc.leftText, "name: Test\ncount: 42")
        XCTAssertTrue(doc.rightText.contains("\"name\""), "JSON pane should be derived from YAML source")
        XCTAssertTrue(doc.rightText.contains("42"))
        XCTAssertNil(doc.lastError)
    }

    func testSetSource_JSONLandsInRightPane() {
        let doc = Document() // left = YAML, right = JSON
        doc.setSource("{\"a\": 1}", format: .json)

        XCTAssertEqual(doc.editingPane, .right)
        XCTAssertEqual(doc.rightText, "{\"a\": 1}")
        XCTAssertTrue(doc.leftText.contains("a:"), "YAML pane should be derived from JSON source")
    }

    func testSetSource_AdoptsFormatIntoLeftWhenNeitherPaneMatches() {
        let doc = Document() // left = YAML, right = JSON — neither is TOML
        doc.setSource("a = 1", format: .toml)

        XCTAssertEqual(doc.leftFormat, .toml)
        XCTAssertEqual(doc.editingPane, .left)
        XCTAssertEqual(doc.leftText, "a = 1")
    }

    // MARK: - changeFormat

    func testChangeFormat_EditingPaneConvertsItsOwnTextInPlace() {
        let doc = Document() // left = YAML (editing), right = JSON
        doc.setSource("name: Test", format: .yaml)
        XCTAssertEqual(doc.editingPane, .left)

        // Switch the editing pane from YAML to JSON: its own text converts in place.
        doc.changeFormat(of: .left, to: .json)

        XCTAssertEqual(doc.leftFormat, .json)
        XCTAssertTrue(doc.leftText.contains("\"name\""), "Left pane text should now be JSON")
        XCTAssertNil(doc.lastError)
    }

    func testChangeFormat_NonEditingPaneRederivesFromSource() {
        let doc = Document() // left = YAML (editing), right = JSON
        doc.setSource("name: Test", format: .yaml)

        // Switch the non-editing (right) pane from JSON to TOML — re-derive from left.
        doc.changeFormat(of: .right, to: .toml)

        XCTAssertEqual(doc.rightFormat, .toml)
        XCTAssertTrue(doc.rightText.contains("name"), "TOML pane should be re-derived from YAML source")
        XCTAssertTrue(doc.rightText.contains("="), "TOML uses key = value syntax")
        XCTAssertNil(doc.lastError)
    }

    func testChangeFormat_NoOpWhenSameFormat() {
        let doc = Document()
        doc.setSource("name: Test", format: .yaml)
        let before = doc.leftText
        doc.changeFormat(of: .left, to: .yaml)
        XCTAssertEqual(doc.leftText, before)
    }

    // MARK: - convert

    func testConvert_EmptySourceClearsTargetWithoutError() {
        let doc = Document()
        doc.editingPane = .left
        doc.leftText = "   "
        doc.rightText = "stale"
        doc.convert(from: .left)

        XCTAssertEqual(doc.rightText, "")
        XCTAssertNil(doc.lastError)
    }

    func testConvert_InvalidSourceSetsError() {
        let doc = Document()
        doc.editingPane = .right // right = JSON
        doc.rightText = "{ not valid json"
        doc.convert(from: .right)

        XCTAssertNotNil(doc.lastError)
    }

    // MARK: - contentString

    func testContentString_ReusesPaneTextVerbatim() throws {
        let doc = Document() // left = YAML, right = JSON
        doc.setSource("name: Test", format: .yaml)

        // YAML already shown in the left pane — returned verbatim.
        XCTAssertEqual(try doc.contentString(in: .yaml), doc.leftText)
    }

    func testContentString_ConvertsToUnshownFormat() throws {
        let doc = Document() // left = YAML, right = JSON; neither is TOML
        doc.setSource("name: Test", format: .yaml)

        let toml = try doc.contentString(in: .toml)
        XCTAssertTrue(toml.contains("name"))
        XCTAssertTrue(toml.contains("="))
    }

    // MARK: - format detection

    func testDetectFormat_ByExtension() {
        let url = URL(fileURLWithPath: "/tmp/config.toml")
        XCTAssertEqual(Document.detectFormat(for: url, content: "a = 1"), .toml)

        let toon = URL(fileURLWithPath: "/tmp/data.toon")
        XCTAssertEqual(Document.detectFormat(for: toon, content: ""), .toon)
    }

    func testDetectFormat_FallsBackToContentForUnknownExtension() {
        let url = URL(fileURLWithPath: "/tmp/data.txt")
        XCTAssertEqual(Document.detectFormat(for: url, content: "{\"a\": 1}"), .json)
    }
}
