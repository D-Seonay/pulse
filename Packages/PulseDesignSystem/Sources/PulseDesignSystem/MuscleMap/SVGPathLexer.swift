/// Single-pass lexer over the Unicode scalars of an SVG `d` attribute.
struct SVGPathLexer {
    private let scalars: [Unicode.Scalar]
    private(set) var offset = 0

    init(_ data: String) {
        scalars = Array(data.unicodeScalars)
    }

    var peek: Unicode.Scalar? {
        offset < scalars.count ? scalars[offset] : nil
    }

    /// True if the next scalar can start a number (sign, digit or point).
    var startsNumber: Bool {
        guard let scalar = peek else { return false }
        return Self.isDigit(scalar) || scalar == "-" || scalar == "+" || scalar == "."
    }

    mutating func advance() {
        offset += 1
    }

    /// Skips whitespace and commas.
    mutating func skipSeparators() {
        while let scalar = peek, scalar == "," || scalar == " " || scalar == "\n" || scalar == "\t" || scalar == "\r" {
            offset += 1
        }
    }

    mutating func number(for command: Character) throws -> Double {
        skipSeparators()
        let start = offset
        guard let value = scanNumber() else {
            throw SVGPathError.missingNumber(command: command, offset: start)
        }
        return value
    }

    /// Arc flags are a single character `0` or `1`, with no mandatory separator.
    mutating func flag(for command: Character) throws -> Bool {
        skipSeparators()
        guard let scalar = peek, scalar == "0" || scalar == "1" else {
            throw SVGPathError.missingNumber(command: command, offset: offset)
        }
        offset += 1
        return scalar == "1"
    }

    private mutating func scanNumber() -> Double? {
        let start = offset
        if let sign = peek, sign == "-" || sign == "+" { offset += 1 }
        let integerDigits = skipDigits()
        var fractionDigits = 0
        if peek == "." {
            offset += 1
            fractionDigits = skipDigits()
        }
        guard integerDigits + fractionDigits > 0 else {
            offset = start
            return nil
        }
        skipExponent()
        var text = String.UnicodeScalarView()
        text.append(contentsOf: scalars[start..<offset])
        guard let value = Double(String(text)), value.isFinite else {
            offset = start
            return nil
        }
        return value
    }

    /// Only swallows the exponent if it is complete (`e`, optional sign, at least one digit).
    private mutating func skipExponent() {
        guard let marker = peek, marker == "e" || marker == "E" else { return }
        let saved = offset
        offset += 1
        if let sign = peek, sign == "-" || sign == "+" { offset += 1 }
        if skipDigits() == 0 { offset = saved }
    }

    private mutating func skipDigits() -> Int {
        let start = offset
        while let scalar = peek, Self.isDigit(scalar) { offset += 1 }
        return offset - start
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x30 && scalar.value <= 0x39
    }
}
