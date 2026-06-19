import XCTest
@testable import Transmute

/// Regression coverage for the toml++ internal-assertion crash.
///
/// toml++ (vendored by TOMLKit) guards `parse_key()` with `TOML_ASSERT_ASSUME`,
/// which lowers to a hard `assert()`/`abort()` unless its assertions are
/// neutralized at compile time. Malformed-but-realistic input — the kind the
/// live converter sees on *every keystroke* while a TOML pane is being typed —
/// trips that assertion (`toml.hpp:15481`) and takes the whole app down with
/// SIGABRT, which no Swift `do/catch` can intercept.
///
/// The build neutralizes the assertion (`-Xcxx '-DTOML_ASSERT(expr)='`) so the
/// parser falls through to its real error path and TOMLKit throws a catchable
/// Swift error instead. If this test *aborts the test runner* rather than
/// passing, the build is missing that flag — see build-app.sh.
final class TOMLRobustnessTests: XCTestCase {
    func testMalformedTOMLThrowsInsteadOfAborting() throws {
        let codec = TOMLCodec()
        let malformed = [
            "[!]",        // table header with a non-key starting char
            "[",          // unterminated header (mid-typing)
            "[foo",       // unterminated header with a partial key
            "![x]\n",     // bare line starting with a non-key char
            "[ =",        // header then an unexpected '='
            "[[",         // unterminated array-of-tables header
            "[a.",        // unterminated dotted header
            "[a.]",       // dotted header with an empty trailing segment
            "[\"",        // unterminated quoted-key header
            "[1",         // header starting in a non-key context
            "a =",        // key/value pair with a missing value
            "= 1",        // value with a missing key
        ]
        for input in malformed {
            XCTAssertThrowsError(
                try codec.parse(input),
                "expected a thrown error (not an abort) for malformed TOML: \(input.debugDescription)"
            )
        }
    }

    func testValidTOMLStillParses() throws {
        let value = try TOMLCodec().parse("[server]\nhost = \"localhost\"\nport = 8080\n")
        let dict = try XCTUnwrap(value as? [String: Any])
        let server = try XCTUnwrap(dict["server"] as? [String: Any])
        XCTAssertEqual(server["host"] as? String, "localhost")
    }
}
