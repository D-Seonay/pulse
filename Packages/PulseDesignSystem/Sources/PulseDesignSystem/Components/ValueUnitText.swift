import SwiftUI

/// A value and its unit on the same baseline: the number in large thin digits (`PulseFont.score`), the unit small next to it
/// (« 54 » + « ms », « 7 » + « h » + « 12 »). A single attributed text: it wraps without breaking at very large sizes, and
/// VoiceOver reads whatever the view that places it says.
public enum ValueUnitText {
    /// A piece of the value: a number, or a unit to write small.
    public struct Part: Equatable, Sendable {
        public let text: String
        public let isUnit: Bool

        public init(text: String, isUnit: Bool) {
            self.text = text
            self.isUnit = isUnit
        }
    }

    /// The number and its unit, given separately. Without a unit, the number alone.
    public static func text(number: String, unit: String, size: CGFloat, unitFont: Font = .body) -> Text {
        text(parts: [Part(text: number, isUnit: false)] + (unit.isEmpty ? [] : [Part(text: unit, isUnit: true)]), size: size,
             unitFont: unitFont)
    }

    /// An already formatted value (« 54 ms », « 7 h 12 », « 1 610 »): `parts` finds its units.
    public static func text(_ value: String, size: CGFloat, unitFont: Font = .body) -> Text {
        text(parts: parts(value), size: size, unitFont: unitFont)
    }

    /// The pieces in order, separated by a non-breaking space at the unit size.
    public static func text(parts: [Part], size: CGFloat, unitFont: Font = .body) -> Text {
        var result = AttributedString()
        for (index, part) in parts.enumerated() {
            if index > 0 {
                var space = AttributedString("\u{00A0}")
                space.font = unitFont
                result.append(space)
            }
            var run = AttributedString(part.text)
            run.font = part.isUnit ? unitFont : PulseFont.score(size: size)
            run.foregroundColor = part.isUnit ? PulsePalette.text2 : PulsePalette.text
            result.append(run)
        }
        return Text(result)
    }

    /// Splits a value at spaces: a piece with a digit is a number, the others are units (« ms », « h », « % »). Neighboring
    /// numbers stay together, with their thousands separator (« 1 610 »). A value with no digit at all (« — ») stays whole,
    /// in large size.
    public static func parts(_ value: String) -> [Part] {
        let tokens = value.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.contains(where: hasDigit) else { return value.isEmpty ? [] : [Part(text: value, isUnit: false)] }
        var parts: [Part] = []
        var rest = Substring(value)
        for token in tokens {
            guard let range = rest.range(of: token) else { continue }
            let separator = String(rest[rest.startIndex..<range.lowerBound])
            rest = rest[range.upperBound...]
            let isUnit = !hasDigit(token)
            if let last = parts.last, !last.isUnit, !isUnit {
                // Two neighboring numbers: just one, with the original space (the thousands separator).
                parts[parts.count - 1] = Part(text: last.text + separator + token, isUnit: false)
            } else {
                parts.append(Part(text: token, isUnit: isUnit))
            }
        }
        return parts
    }

    private static func hasDigit(_ token: String) -> Bool {
        token.contains(where: \.isNumber)
    }
}
