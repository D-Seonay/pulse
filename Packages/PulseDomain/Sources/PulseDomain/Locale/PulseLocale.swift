import Foundation

/// La locale de l'app (#95) : la langue de l'interface, français ou anglais, et la région de l'iPhone (séparateurs des nombres,
/// système de mesure, premier jour de la semaine). Tous les textes formatés à l'écran et dits par la voix la suivent, comme le
/// README de l'export CSV (#269) ; les colonnes et les valeurs de l'export, les noms de fichiers et les formats machine restent
/// indépendants de la langue.
public enum PulseLocale {
    /// La locale d'une portée, à la place de `current` : tests et aperçus qui vérifient un texte dans une autre langue.
    @TaskLocal public static var scoped: Locale?

    /// La locale de l'app. En français avec la région France, c'est `fr_FR` : rien ne change à l'écran par rapport aux versions
    /// d'avant l'anglais.
    public static var current: Locale {
        if let scoped { return scoped }
        let locale = resolved(system: .autoupdatingCurrent, interfaceLanguage: Bundle.main.preferredLocalizations.first,
                              hasLocalizations: !Bundle.main.localizations.filter { $0 != "Base" }.isEmpty)
        return isFrench(locale) ? frenchStyled(locale) : locale
    }

    /// En français, l'écriture de France quelle que soit la région : virgule décimale, espace fine entre les milliers et heures
    /// sur 24 h, comme les textes du catalogue (« RPE 7,5 », « 22:00 ») et la touche « Virgule » du clavier. La région garde son
    /// système de mesure (miles aux États-Unis) et son premier jour de la semaine.
    static func frenchStyled(_ locale: Locale) -> Locale {
        var components = Locale.Components(locale: locale)
        components.measurementSystem = locale.measurementSystem
        components.firstDayOfWeek = locale.firstDayOfWeek
        components.region = .france
        components.hourCycle = .zeroToTwentyThree
        return Locale(components: components)
    }

    /// La locale du système, avec la langue de l'interface quand elles diffèrent (un iPhone en allemand lit l'app en anglais, sa langue
    /// de secours) : une date ou un nombre ne mélange jamais deux langues dans une même phrase. Sans traductions dans le paquet
    /// principal (outil de test), la locale du système telle quelle.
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

    /// L'app est-elle en français ?
    public static func isFrench(_ locale: Locale = current) -> Bool {
        locale.language.languageCode == .french
    }

    /// Le nombre, tel qu'il est écrit ou dit, prend-il le singulier ? En français sous 2 (« 1,5 kilo », « 0 série »), en anglais
    /// seulement pour 1 (« 1.5 kilograms », « 0 sets »).
    public static func takesSingular(_ value: Double, locale: Locale = current) -> Bool {
        isFrench(locale) ? abs(value) < 2 : abs(value) == 1
    }
}
