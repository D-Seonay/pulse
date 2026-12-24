import Foundation

/// The app locale (#95): the interface language, French or English, and the iPhone's region (number separators,
/// measurement system, first day of the week). All texts formatted on screen and spoken by the voice follow it, like the
/// CSV export README (#269); the export's columns and values, file names and machine formats stay
/// independent of the language.
public enum PulseLocale {
    /// The locale of a scope, in place of `current`: tests and previews that check a text in another language.
    @TaskLocal public static var scoped: Locale?

    /// The app locale. In French with the France region, it is `fr_FR`: nothing changes on screen compared with the versions
    /// before English.
    public static var current: Locale {
        if let scoped { return scoped }
        let locale = resolved(system: .autoupdatingCurrent, interfaceLanguage: Bundle.main.preferredLocalizations.first,
                              hasLocalizations: !Bundle.main.localizations.filter { $0 != "Base" }.isEmpty)
        return isFrench(locale) ? frenchStyled(locale) : locale
    }

    /// In French, France's conventions whatever the region: decimal comma, thin space between thousands and 24 h
    /// time, like the catalog texts (« RPE 7,5 », « 22:00 ») and the « Virgule » key of the keyboard. The region keeps its
    /// measurement system (miles in the United States) and its first day of the week.
    static func frenchStyled(_ locale: Locale) -> Locale {
        var components = Locale.Components(locale: locale)
        components.measurementSystem = locale.measurementSystem
        components.firstDayOfWeek = locale.firstDayOfWeek
        components.region = .france
        components.hourCycle = .zeroToTwentyThree
        return Locale(components: components)
    }

    /// The system locale, with the interface language when they differ (an iPhone in German reads the app in English, its fallback
    /// language): a date or a number never mixes two languages in one sentence. Without translations in the main
    /// bundle (test tool), the system locale as is.
    static func resolved(system: Locale, interfaceLanguage: String?, hasLocalizations: Bool) -> Locale {
        guard hasLocalizations, let interfaceLanguage else { return system }
        let language = Locale.Language(identifier: interfaceLanguage)
        guard let code = language.languageCode, system.language.languageCode != code else { return system }
        var components = Locale.Components(locale: system)
        components.languageComponents.languageCode = code
        components.languageComponents.script = language.script
        if components.region == nil { components.region = system.region }
        return Locale(components: components)
    }

    /// Is the app in French?
    public static func isFrench(_ locale: Locale = current) -> Bool {
        locale.language.languageCode == .french
    }

    /// Does the number, as written or spoken, take the singular? In French below 2 (« 1,5 kilo », « 0 série »), in English
    /// only for 1 (« 1.5 kilograms », « 0 sets »).
    public static func takesSingular(_ value: Double, locale: Locale = current) -> Bool {
        isFrench(locale) ? abs(value) < 2 : abs(value) == 1
    }
}
