import Foundation

/// A localized text: French is required, English is optional (spec M2 §4.1).
public struct LocalizedText: Sendable, Equatable, Codable {
    public var fr: String
    public var en: String?

    public init(fr: String, en: String? = nil) {
        self.fr = fr
        self.en = en
    }

    /// The text in the app's language: English when the app is in English and it exists, French otherwise.
    public var localized: String { localized(for: PulseLocale.current) }

    public func localized(for locale: Locale) -> String {
        guard !PulseLocale.isFrench(locale), let en, !en.isEmpty else { return fr }
        return en
    }
}

/// A localized list of texts (instructions, common mistakes).
public struct LocalizedList: Sendable, Equatable, Codable {
    public var fr: [String]
    public var en: [String]?

    public init(fr: [String], en: [String]? = nil) {
        self.fr = fr
        self.en = en
    }

    /// The list in the app's language: the English one when the app is in English and it exists, the French one otherwise.
    public var localized: [String] { localized(for: PulseLocale.current) }

    public func localized(for locale: Locale) -> [String] {
        guard !PulseLocale.isFrench(locale), let en, !en.isEmpty else { return fr }
        return en
    }
}
