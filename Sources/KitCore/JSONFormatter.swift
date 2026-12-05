import Foundation

/// Validates JSON grammar and rewrites only whitespace outside string tokens.
/// No decoded values pass through Foundation's numeric or dictionary types.
public enum JSONFormatter {
    public enum FormattingError: Error, LocalizedError {
        case invalidJSON
        public var errorDescription: String? { "invalid json" }
    }

    public static func format(_ text: String) throws -> String {
        var parser = Parser(bytes: Array(text.utf8))
        return try parser.format()
    }

    private struct Parser {
        enum State { case value, key, colon, objectNext, arrayNext }
        let bytes: [UInt8]
        var index = 0
        var depth = 0
        var output: [UInt8] = []

        mutating func format() throws -> String {
            var states: [State] = [.value]
            while let state = states.popLast() {
                whitespace()
                switch state {
                case .value:
                    guard index < bytes.count else { throw FormattingError.invalidJSON }
                    switch bytes[index] {
                    case 123, 91: // { [
                        let object = bytes[index] == 123
                        let close: UInt8 = object ? 125 : 93
                        output.append(bytes[index]); index += 1
                        whitespace()
                        if consume(close) { output.append(close) }
                        else {
                            depth += 1; newline()
                            if object { states.append(contentsOf: [.objectNext, .value, .colon, .key]) }
                            else { states.append(contentsOf: [.arrayNext, .value]) }
                        }
                    case 34: try string()
                    case 116: try literal("true")
                    case 102: try literal("false")
                    case 110: try literal("null")
                    case 45, 48...57: try number()
                    default: throw FormattingError.invalidJSON
                    }
                case .key: try string()
                case .colon:
                    guard consume(58) else { throw FormattingError.invalidJSON }
                    output.append(contentsOf: [58, 32])
                case .objectNext, .arrayNext:
                    let object = state == .objectNext
                    let close: UInt8 = object ? 125 : 93
                    if consume(close) {
                        depth -= 1; newline(); output.append(close)
                    } else {
                        guard consume(44) else { throw FormattingError.invalidJSON }
                        output.append(44); newline()
                        if object { states.append(contentsOf: [.objectNext, .value, .colon, .key]) }
                        else { states.append(contentsOf: [.arrayNext, .value]) }
                    }
                }
            }
            whitespace()
            guard index == bytes.count else { throw FormattingError.invalidJSON }
            return String(decoding: output, as: UTF8.self)
        }

        mutating func whitespace() {
            while index < bytes.count, [9, 10, 13, 32].contains(bytes[index]) { index += 1 }
        }

        mutating func consume(_ byte: UInt8) -> Bool {
            guard index < bytes.count, bytes[index] == byte else { return false }
            index += 1
            return true
        }

        mutating func newline() {
            output.append(10)
            output.append(contentsOf: repeatElement(32, count: depth * 2))
        }

        mutating func literal(_ token: String) throws {
            let tokenBytes = Array(token.utf8)
            guard bytes[index...].starts(with: tokenBytes) else { throw FormattingError.invalidJSON }
            output.append(contentsOf: tokenBytes); index += tokenBytes.count
        }

        mutating func string() throws {
            let start = index
            guard consume(34) else { throw FormattingError.invalidJSON }
            while index < bytes.count {
                let byte = bytes[index]; index += 1
                if byte == 34 {
                    output.append(contentsOf: bytes[start..<index])
                    return
                }
                guard byte >= 32 else { throw FormattingError.invalidJSON }
                if byte == 92 {
                    guard index < bytes.count else { throw FormattingError.invalidJSON }
                    let escape = bytes[index]; index += 1
                    if escape == 117 {
                        for _ in 0..<4 {
                            guard index < bytes.count,
                                  (48...57).contains(bytes[index]) || (65...70).contains(bytes[index]) ||
                                  (97...102).contains(bytes[index]) else { throw FormattingError.invalidJSON }
                            index += 1
                        }
                    } else if ![34, 92, 47, 98, 102, 110, 114, 116].contains(escape) {
                        throw FormattingError.invalidJSON
                    }
                }
            }
            throw FormattingError.invalidJSON
        }

        mutating func number() throws {
            let start = index
            _ = consume(45)
            if !consume(48) {
                guard index < bytes.count, (49...57).contains(bytes[index]) else { throw FormattingError.invalidJSON }
                digits()
            }
            if consume(46) {
                let fraction = index; digits()
                guard index > fraction else { throw FormattingError.invalidJSON }
            }
            if consume(101) || consume(69) {
                if !consume(43) { _ = consume(45) }
                let exponent = index; digits()
                guard index > exponent else { throw FormattingError.invalidJSON }
            }
            output.append(contentsOf: bytes[start..<index])
        }

        mutating func digits() {
            while index < bytes.count, (48...57).contains(bytes[index]) { index += 1 }
        }
    }
}
