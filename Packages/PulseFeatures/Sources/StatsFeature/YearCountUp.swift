import Foundation

/// The review figures that count up: « 412,3 t » goes through « 0 t », « 187,6 t »... before stopping on the written value.
/// Each number of the string counts up at the same time (« 7 h 40 », « +17,5 kg »), with the decimals and the thousands
/// separator of the final value; the rest of the text does not move. At the end (`progress` at 1), the original string
/// comes back as is.
nonisolated enum YearCountUp {
    /// The string to show when the count is at `progress` (0…1).
    static func partial(_ value: String, progress: Double) -> String {
        guard progress.isFinite, progress < 1 else { return value }
        let share = max(progress, 0)
        let characters = Array(value)
        var result = ""
        var index = 0
        while index < characters.count {
            guard characters[index].isASCIIDigit else {
                result.append(characters[index])
                index += 1
                continue
            }
            let end = numberEnd(characters, from: index)
            result += scaled(String(characters[index..<end]), by: share)
            index = end
        }
        return result
    }

    /// The possible separators within a number: decimals and thousands, including the French non-breaking spaces.
    private static let separators: Set<Character> = [",", ".", " ", "\u{00A0}", "\u{202F}"]

    /// The end of the number that starts at `start`: digits, and a separator only if a digit follows. A space separates
    /// thousands only before exactly three digits (« 1 610 kg », but « 7 h 40 » and « 62 → 58 » are two numbers).
    private static func numberEnd(_ characters: [Character], from start: Int) -> Int {
        var index = start
        while index < characters.count {
            let character = characters[index]
            if character.isASCIIDigit {
                index += 1
            } else if separators.contains(character), index + 1 < characters.count, characters[index + 1].isASCIIDigit {
                if character.isWhitespace, digitRun(characters, from: index + 1) != 3 { break }
                index += 1
            } else {
                break
            }
        }
        return index
    }

    private static func digitRun(_ characters: [Character], from start: Int) -> Int {
        var count = 0
        while start + count < characters.count, characters[start + count].isASCIIDigit { count += 1 }
        return count
    }

    /// A written number (« 1 610 », « 117,5 », « 909,000 ») multiplied by `share`, rewritten in the same form. A separator followed
    /// by exactly three digits separates thousands (Pulse never writes three decimals), any other marks decimals.
    private static func scaled(_ number: String, by share: Double) -> String {
        let characters = Array(number)
        var digits = ""
        var fractionDigits = 0
        var decimalSeparator: Character?
        var groupSeparator: Character?
        for (index, character) in characters.enumerated() {
            if character.isASCIIDigit {
                digits.append(character)
                if decimalSeparator != nil { fractionDigits += 1 }
            } else if decimalSeparator == nil, digitRun(characters, from: index + 1) == 3 {
                groupSeparator = groupSeparator ?? character
            } else {
                decimalSeparator = character
            }
        }
        guard let whole = Int(digits) else { return number }
        let factor = Int(pow(10, Double(fractionDigits)))
        // Rounded down: the final value only appears at the end of the count.
        let units = Int((Double(whole) * share).rounded(.down))
        var text = grouped(String(units / factor), separator: groupSeparator)
        if let decimalSeparator, fractionDigits > 0 {
            let fraction = String(units % factor)
            text += String(decimalSeparator) + String(repeating: "0", count: fractionDigits - fraction.count) + fraction
        }
        return text
    }

    private static func grouped(_ integer: String, separator: Character?) -> String {
        guard let separator, integer.count > 3 else { return integer }
        var result = ""
        for (offset, digit) in integer.enumerated() {
            if offset > 0, (integer.count - offset) % 3 == 0 { result.append(separator) }
            result.append(digit)
        }
        return result
    }
}

private extension Character {
    nonisolated var isASCIIDigit: Bool { isASCII && isNumber }
}
