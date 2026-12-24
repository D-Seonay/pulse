import Foundation

/// Text normalization for search and for matching Hevy names.
public enum SearchText {
    private static let french = Locale(identifier: "fr_FR")

    /// Lowercase, no diacritics, punctuation and dashes replaced by a space, spaces collapsed and trimmed.
    public static func fold(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: french)
        let spaced = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(spaced).split(separator: " ").joined(separator: " ")
    }
}
