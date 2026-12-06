/// A JSON value that works without Foundation, reflection or Codable, so Embedded Swift can use it.
public enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(JSONNumber)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public static func integer(_ value: Int) -> Self {
        .number(JSONNumber(value))
    }
}

/// A JSON number that keeps its exact literal, so no precision is lost before validation.
public struct JSONNumber: Equatable, Sendable {
    public let literal: String

    public init(_ value: Int) {
        literal = String(value)
    }

    init(validLiteral: String) {
        literal = validLiteral
    }

    /// The number when it is an exact integer within `Int32`, such as `5`, `5.0` or `5e0`.
    public var exactInt32: Int? {
        var bytes = Array(literal.utf8)[...]
        let negative = bytes.first == UInt8(ascii: "-")
        if negative { bytes.removeFirst() }

        var digits: [UInt8] = []
        var scale = 0
        var exponent = 0
        var section = 0  // 0: integer part, 1: fraction, 2: exponent
        var exponentNegative = false
        for byte in bytes {
            switch byte {
            case UInt8(ascii: "."):
                section = 1
            case UInt8(ascii: "e"), UInt8(ascii: "E"):
                section = 2
            case UInt8(ascii: "+"):
                break
            case UInt8(ascii: "-"):
                exponentNegative = true
            default:
                let digit = Int(byte - UInt8(ascii: "0"))
                switch section {
                case 0:
                    digits.append(byte)
                case 1:
                    digits.append(byte)
                    scale -= 1
                default:
                    // Saturate: any exponent this large already rules out an Int32.
                    exponent = min(exponent * 10 + digit, 1_000_000)
                }
            }
        }
        scale += exponentNegative ? -exponent : exponent

        while let first = digits.first, first == UInt8(ascii: "0") { digits.removeFirst() }
        if digits.isEmpty { return 0 }
        while scale < 0, digits.last == UInt8(ascii: "0") {
            digits.removeLast()
            scale += 1
        }
        guard scale >= 0, digits.count + scale <= 10 else { return nil }

        // Int64 even on 32-bit WebAssembly, where Int has 32 bits.
        var magnitude: Int64 = 0
        for digit in digits { magnitude = magnitude * 10 + Int64(digit - UInt8(ascii: "0")) }
        for _ in 0..<scale { magnitude *= 10 }
        let value = negative ? -magnitude : magnitude
        guard value >= Int64(Int32.min), value <= Int64(Int32.max) else { return nil }
        return Int(value)
    }
}

public struct JSONSyntaxError: Error, Equatable {
    public init() {}
}

extension JSONValue {
    /// Parses one strict RFC 8259 JSON text: no trailing commas, leading zeros or bare literals.
    public init(parsing text: String) throws(JSONSyntaxError) {
        var parser = JSONParser(bytes: Array(text.utf8))
        self = try parser.parseDocument()
    }

    /// Compact JSON with object keys sorted, so equal values always serialize the same way.
    public var serialized: String {
        var output = ""
        write(to: &output)
        return output
    }

    private func write(to output: inout String) {
        switch self {
        case .null:
            output += "null"
        case .bool(let value):
            output += value ? "true" : "false"
        case .number(let number):
            output += number.literal
        case .string(let string):
            Self.write(string, to: &output)
        case .array(let values):
            output += "["
            for (index, value) in values.enumerated() {
                if index > 0 { output += "," }
                value.write(to: &output)
            }
            output += "]"
        case .object(let members):
            output += "{"
            for (index, key) in members.keys.sorted().enumerated() {
                if index > 0 { output += "," }
                Self.write(key, to: &output)
                output += ":"
                members[key]!.write(to: &output)
            }
            output += "}"
        }
    }

    private static func write(_ string: String, to output: inout String) {
        output += "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": output += "\\\""
            case "\\": output += "\\\\"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            case "\u{08}": output += "\\b"
            case "\u{0C}": output += "\\f"
            default:
                if scalar.value < 0x20 {
                    let hex = Array("0123456789abcdef".unicodeScalars)
                    output += "\\u00"
                    output.unicodeScalars.append(hex[Int(scalar.value >> 4)])
                    output.unicodeScalars.append(hex[Int(scalar.value & 0xF)])
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
    }
}

private struct JSONParser {
    private static let maximumDepth = 64

    let bytes: [UInt8]
    var index = 0
    var depth = 0

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func parseDocument() throws(JSONSyntaxError) -> JSONValue {
        let value = try parseValue()
        skipWhitespace()
        guard index == bytes.count else { throw JSONSyntaxError() }
        return value
    }

    private mutating func parseValue() throws(JSONSyntaxError) -> JSONValue {
        skipWhitespace()
        guard let byte = peek() else { throw JSONSyntaxError() }
        switch byte {
        case UInt8(ascii: "{"):
            return try parseObject()
        case UInt8(ascii: "["):
            return try parseArray()
        case UInt8(ascii: "\""):
            return .string(try parseString())
        case UInt8(ascii: "t"):
            try expect("true")
            return .bool(true)
        case UInt8(ascii: "f"):
            try expect("false")
            return .bool(false)
        case UInt8(ascii: "n"):
            try expect("null")
            return .null
        default:
            return .number(try parseNumber())
        }
    }

    private mutating func parseObject() throws(JSONSyntaxError) -> JSONValue {
        try enter()
        index += 1
        var members: [String: JSONValue] = [:]
        skipWhitespace()
        if consume(UInt8(ascii: "}")) {
            depth -= 1
            return .object(members)
        }
        while true {
            skipWhitespace()
            guard peek() == UInt8(ascii: "\"") else { throw JSONSyntaxError() }
            let key = try parseString()
            skipWhitespace()
            guard consume(UInt8(ascii: ":")) else { throw JSONSyntaxError() }
            members[key] = try parseValue()
            skipWhitespace()
            if consume(UInt8(ascii: "}")) { break }
            guard consume(UInt8(ascii: ",")) else { throw JSONSyntaxError() }
        }
        depth -= 1
        return .object(members)
    }

    private mutating func parseArray() throws(JSONSyntaxError) -> JSONValue {
        try enter()
        index += 1
        var values: [JSONValue] = []
        skipWhitespace()
        if consume(UInt8(ascii: "]")) {
            depth -= 1
            return .array(values)
        }
        while true {
            values.append(try parseValue())
            skipWhitespace()
            if consume(UInt8(ascii: "]")) { break }
            guard consume(UInt8(ascii: ",")) else { throw JSONSyntaxError() }
        }
        depth -= 1
        return .array(values)
    }

    private mutating func parseString() throws(JSONSyntaxError) -> String {
        index += 1
        var scalars = String.UnicodeScalarView()
        var raw: [UInt8] = []

        func flush(_ raw: inout [UInt8], into scalars: inout String.UnicodeScalarView) throws(JSONSyntaxError) {
            guard !raw.isEmpty else { return }
            guard let text = String(validating: raw, as: UTF8.self) else { throw JSONSyntaxError() }
            scalars.append(contentsOf: text.unicodeScalars)
            raw.removeAll(keepingCapacity: true)
        }

        while let byte = next() {
            switch byte {
            case UInt8(ascii: "\""):
                try flush(&raw, into: &scalars)
                return String(scalars)
            case UInt8(ascii: "\\"):
                try flush(&raw, into: &scalars)
                guard let escape = next() else { throw JSONSyntaxError() }
                switch escape {
                case UInt8(ascii: "\""): scalars.append("\"")
                case UInt8(ascii: "\\"): scalars.append("\\")
                case UInt8(ascii: "/"): scalars.append("/")
                case UInt8(ascii: "b"): scalars.append("\u{08}")
                case UInt8(ascii: "f"): scalars.append("\u{0C}")
                case UInt8(ascii: "n"): scalars.append("\n")
                case UInt8(ascii: "r"): scalars.append("\r")
                case UInt8(ascii: "t"): scalars.append("\t")
                case UInt8(ascii: "u"):
                    scalars.append(try parseEscapedScalar())
                default:
                    throw JSONSyntaxError()
                }
            case 0..<0x20:
                throw JSONSyntaxError()
            default:
                raw.append(byte)
            }
        }
        throw JSONSyntaxError()
    }

    private mutating func parseEscapedScalar() throws(JSONSyntaxError) -> Unicode.Scalar {
        let first = try parseHexQuad()
        if (0xD800..<0xDC00).contains(first) {
            guard consume(UInt8(ascii: "\\")), consume(UInt8(ascii: "u")) else { throw JSONSyntaxError() }
            let second = try parseHexQuad()
            guard (0xDC00..<0xE000).contains(second) else { throw JSONSyntaxError() }
            let value = 0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00)
            guard let scalar = Unicode.Scalar(value) else { throw JSONSyntaxError() }
            return scalar
        }
        guard let scalar = Unicode.Scalar(first) else { throw JSONSyntaxError() }
        return scalar
    }

    private mutating func parseHexQuad() throws(JSONSyntaxError) -> UInt32 {
        var value: UInt32 = 0
        for _ in 0..<4 {
            guard let byte = next() else { throw JSONSyntaxError() }
            let digit: UInt8
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = byte - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = byte - UInt8(ascii: "a") + 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = byte - UInt8(ascii: "A") + 10
            default: throw JSONSyntaxError()
            }
            value = value << 4 | UInt32(digit)
        }
        return value
    }

    private mutating func parseNumber() throws(JSONSyntaxError) -> JSONNumber {
        let start = index
        _ = consume(UInt8(ascii: "-"))
        if consume(UInt8(ascii: "0")) {
            if let byte = peek(), isDigit(byte) { throw JSONSyntaxError() }
        } else {
            guard consumeDigits() else { throw JSONSyntaxError() }
        }
        if consume(UInt8(ascii: ".")) {
            guard consumeDigits() else { throw JSONSyntaxError() }
        }
        if consume(UInt8(ascii: "e")) || consume(UInt8(ascii: "E")) {
            if !consume(UInt8(ascii: "+")) { _ = consume(UInt8(ascii: "-")) }
            guard consumeDigits() else { throw JSONSyntaxError() }
        }
        guard let literal = String(validating: bytes[start..<index], as: UTF8.self) else {
            throw JSONSyntaxError()
        }
        return JSONNumber(validLiteral: literal)
    }

    private mutating func consumeDigits() -> Bool {
        let start = index
        while let byte = peek(), isDigit(byte) { index += 1 }
        return index > start
    }

    private func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private mutating func expect(_ literal: String) throws(JSONSyntaxError) {
        for byte in literal.utf8 {
            guard next() == byte else { throw JSONSyntaxError() }
        }
    }

    private mutating func enter() throws(JSONSyntaxError) {
        depth += 1
        guard depth <= Self.maximumDepth else { throw JSONSyntaxError() }
    }

    private mutating func skipWhitespace() {
        while let byte = peek(),
              byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\n")
                || byte == UInt8(ascii: "\r") || byte == UInt8(ascii: "\t") {
            index += 1
        }
    }

    private func peek() -> UInt8? {
        index < bytes.count ? bytes[index] : nil
    }

    private mutating func next() -> UInt8? {
        guard index < bytes.count else { return nil }
        defer { index += 1 }
        return bytes[index]
    }

    private mutating func consume(_ byte: UInt8) -> Bool {
        guard peek() == byte else { return false }
        index += 1
        return true
    }
}
