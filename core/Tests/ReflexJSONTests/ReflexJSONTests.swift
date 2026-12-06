import ReflexJSON
import Testing

@Test(arguments: ["{\"a\":1,}", "[1,]", "01", "-", "1.", ".5", "1e", "\"\\x\"", "\"\u{01}\"", "tru", "{} {}", "\"\\ud800\""])
func rejectsInvalidJSON(_ text: String) {
    #expect(throws: JSONSyntaxError.self) { try JSONValue(parsing: text) }
}

@Test func parsesNestedValuesAndEscapes() throws {
    let value = try JSONValue(parsing: #" {"b": [true, null, -1.5e2], "a": "\u00e9\ud83d\ude00\n"} "#)
    #expect(value == .object([
        "a": .string("é😀\n"),
        "b": .array([.bool(true), .null, .number(try #require(number("-1.5e2")))]),
    ]))
    #expect(value.serialized == #"{"a":"é😀\n","b":[true,null,-1.5e2]}"#)
}

@Test(arguments: [
    ("5", 5), ("-0", 0), ("1.0", 1), ("1e2", 100), ("10e-1", 1), ("2147483647", 2147483647),
    ("-2147483648", -2147483648),
] as [(String, Int)])
func readsExactIntegers(_ literal: String, _ expected: Int) throws {
    #expect(try #require(number(literal)).exactInt32 == expected)
}

@Test(arguments: ["1.5", "2147483648", "-2147483649", "1.00000000000000000001", "1e10", "1e-1", "1e999999999999"])
func rejectsInexactOrOutOfRangeIntegers(_ literal: String) throws {
    #expect(try #require(number(literal)).exactInt32 == nil)
}

private func number(_ literal: String) -> JSONNumber? {
    guard case .number(let number) = try? JSONValue(parsing: literal) else { return nil }
    return number
}
