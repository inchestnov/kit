import KitCore
import XCTest

final class JSONFormatterTests: XCTestCase {
    func testFormatsNestedJSONWithTwoSpacesAndOriginalKeyOrder() throws {
        let source = #" { "z": [true, null, {"b":2,"a":1}], "a": {} } "#
        let expected = """
        {
          "z": [
            true,
            null,
            {
              "b": 2,
              "a": 1
            }
          ],
          "a": {}
        }
        """
        XCTAssertEqual(try JSONFormatter.format(source), expected)
        XCTAssertEqual(try JSONFormatter.format(expected), expected)
    }

    func testPreservesNumberSpellingIncludingLargeIntegersAndExponents() throws {
        let numbers = ["1234567890123456789012345678901234567890", "-0", "1.2300", "1E+9999", "-9.001e-9999"]
        let source = "[" + numbers.joined(separator: ",") + "]"
        XCTAssertEqual(try JSONFormatter.format(source), "[\n  " + numbers.joined(separator: ",\n  ") + "\n]")
    }

    func testPreservesStringEscapesWhitespaceUnicodeAndDuplicateKeys() throws {
        let source = #"{"z":" \t\n\r\b\f\"\\\/\u0041\uD834\uDD1E 🗂️ ","z":"a  b"}"#
        let expected = #"{"# + "\n  " + #""z": " \t\n\r\b\f\"\\\/\u0041\uD834\uDD1E 🗂️ ","# + "\n  " + #""z": "a  b""# + "\n}"
        XCTAssertEqual(try JSONFormatter.format(source), expected)
    }

    func testAcceptsScalarRootsAndEmptyContainers() throws {
        for source in ["true", "false", "null", "123", #""text""#, "[]", "{}"] {
            XCTAssertEqual(try JSONFormatter.format(" \n\t" + source + "\r "), source)
        }
        XCTAssertEqual(try JSONFormatter.format("[ \t ]"), "[]")
        XCTAssertEqual(try JSONFormatter.format("{\n}"), "{}")
    }

    func testRejectsInvalidJSON() {
        let invalid = ["", " ", "{", "[", "[1,]", #"{"a":1,}"#, #"{a:1}"#, #"{"a" 1}"#,
                       "[1 2]", "true false", "01", "-01", "-", "+1", "1.", ".1", "1e", "1e+",
                       "NaN", "Infinity", #""\x20""#, #""\u123z""#, #""unterminated"#,
                       "\"line\nbreak\"", "[true}", "{]", "/* comment */null", "\u{00a0}null"]
        for source in invalid {
            XCTAssertThrowsError(try JSONFormatter.format(source), source)
        }
    }

    func testDeepNestingDoesNotUseCallStack() throws {
        let source = String(repeating: "[", count: 1000) + "0" + String(repeating: "]", count: 1000)
        let formatted = try JSONFormatter.format(source)
        XCTAssertEqual(formatted.filter { !$0.isWhitespace }, source)
    }
}
