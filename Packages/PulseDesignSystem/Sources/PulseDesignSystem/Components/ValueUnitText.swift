import SwiftUI

/// Une valeur et son unité sur la même ligne de base : le nombre en grand chiffre fin (`PulseFont.score`), l'unité en petit à
/// côté (« 54 » + « ms », « 7 » + « h » + « 12 »). Un seul texte attribué : il passe à la ligne sans se couper aux très
/// grandes tailles, et VoiceOver lit ce que la vue qui le pose lui dit.
public enum ValueUnitText {
    /// Un morceau de la valeur : un nombre, ou une unité à écrire en petit.
    public struct Part: Equatable, Sendable {
        public let text: String
        public let isUnit: Bool

        public init(text: String, isUnit: Bool) {
            self.text = text
            self.isUnit = isUnit
        }
    }

    /// Le nombre et son unité, donnés séparément. Sans unité, le nombre seul.
    public static func text(number: String, unit: String, size: CGFloat, unitFont: Font = .body) -> Text {
        text(parts: [Part(text: number, isUnit: false)] + (unit.isEmpty ? [] : [Part(text: unit, isUnit: true)]), size: size,
             unitFont: unitFont)
    }

    /// Une valeur déjà mise en forme (« 54 ms », « 7 h 12 », « 1 610 ») : ses unités sont trouvées par `parts`.
    public static func text(_ value: String, size: CGFloat, unitFont: Font = .body) -> Text {
        text(parts: parts(value), size: size, unitFont: unitFont)
    }

    /// Les morceaux dans l'ordre, séparés d'une espace insécable à la taille de l'unité.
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

    /// Découpe une valeur aux espaces : un morceau qui porte un chiffre est un nombre, les autres des unités (« ms », « h »,
    /// « % »). Les chiffres voisins restent ensemble, avec leur séparateur de milliers (« 1 610 »). Une valeur sans aucun
    /// chiffre (« — ») reste entière, en grand.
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
                // Deux nombres voisins : un seul, avec l'espace d'origine (le séparateur de milliers).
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
