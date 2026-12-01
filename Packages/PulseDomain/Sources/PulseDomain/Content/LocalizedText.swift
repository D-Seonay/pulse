import Foundation

/// Un texte localisé : le français est obligatoire, l'anglais facultatif (spec M2 §4.1).
public struct LocalizedText: Sendable, Equatable, Codable {
    public var fr: String
    public var en: String?

    public init(fr: String, en: String? = nil) {
        self.fr = fr
        self.en = en
    }

    /// Le texte dans la langue de l'app : l'anglais quand l'app est en anglais et qu'il existe, le français sinon.
    public var localized: String { localized(for: PulseLocale.current) }

    public func localized(for locale: Locale) -> String {
        guard !PulseLocale.isFrench(locale), let en, !en.isEmpty else { return fr }
        return en
    }
}

/// Une liste de textes localisée (consignes, erreurs fréquentes).
public struct LocalizedList: Sendable, Equatable, Codable {
    public var fr: [String]
    public var en: [String]?

    public init(fr: [String], en: [String]? = nil) {
        self.fr = fr
        self.en = en
    }

    /// La liste dans la langue de l'app : l'anglaise quand l'app est en anglais et qu'elle existe, la française sinon.
    public var localized: [String] { localized(for: PulseLocale.current) }

    public func localized(for locale: Locale) -> [String] {
        guard !PulseLocale.isFrench(locale), let en, !en.isEmpty else { return fr }
        return en
    }
}
