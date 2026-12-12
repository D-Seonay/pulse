import Foundation

/// Les chiffres du bilan qui montent : « 412,3 t » passe par « 0 t », « 187,6 t »… avant de s'arrêter sur la valeur écrite.
/// Chaque nombre de la chaîne monte en même temps (« 7 h 40 », « +17,5 kg »), avec les décimales et le séparateur de
/// milliers de la valeur finale ; le reste du texte ne bouge pas. Au bout (`progress` à 1), la chaîne d'origine revient telle
/// quelle.
nonisolated enum YearCountUp {
    /// La chaîne à afficher quand le compte en est à `progress` (0…1).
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

    /// Les séparateurs possibles au sein d'un nombre : décimales et milliers, dont les espaces insécables du français.
    private static let separators: Set<Character> = [",", ".", " ", "\u{00A0}", "\u{202F}"]

    /// La fin du nombre qui commence à `start` : des chiffres, et un séparateur seulement s'il est suivi d'un chiffre. Une
    /// espace ne sépare des milliers que devant trois chiffres tout juste (« 1 610 kg », mais « 7 h 40 » et « 62 → 58 » sont
    /// deux nombres).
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

    /// Un nombre écrit (« 1 610 », « 117,5 », « 909,000 ») multiplié par `share`, réécrit dans la même forme. Un séparateur
    /// suivi de trois chiffres tout juste sépare des milliers (Pulse n'écrit jamais trois décimales), un autre marque les
    /// décimales.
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
        // Arrondi vers le bas : la valeur finale n'apparaît qu'au bout du compte.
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
