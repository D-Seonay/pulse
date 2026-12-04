import Foundation

/// Les textes affichés et parlés des écrans de la montre (spec V2c §4.3 et §7), en français pour source, comme ceux de l'iPhone
/// (`LiveSessionText`) : la même phrase s'écrit pareil sur les deux appareils. Les nombres suivent `locale` (celle de la montre).
public enum WatchSessionText {
    static let dash = "\u{2014}"

    // MARK: Affichage

    /// « Série 2 sur 4 », « Échauffement · série 1 sur 2 ».
    public static func setTitle(_ set: WatchSet, locale: Locale = .current) -> String {
        let number = set.number
        let count = set.count
        return set.kind == .warmup
            ? String(localized: "Échauffement · série \(number) sur \(count)", bundle: bundle(locale))
            : String(localized: "Série \(number) sur \(count)", bundle: bundle(locale))
    }

    /// « 70 kg × 5 », « +10 kg × 8 », « −20 kg × 6 », « 8 rép. », « 45 s » ; « — » pour une valeur qui manque.
    public static func values(
        _ set: WatchSet, weightKg: Double?, reps: Int?, durationSeconds: Int?, unit: WatchWeightUnit = .kg, locale: Locale = .current
    ) -> String {
        let load = loadText(set, weightKg: weightKg, unit: unit, locale: locale)
        let value: String? = set.tracksDuration
            ? durationSeconds.map { String(localized: "\($0) s", bundle: bundle(locale)) }
            : reps.map { "\($0)" }
        switch (load, value) {
        case let (load?, value): return joined(load, value ?? dash, locale: locale)
        case let (nil, value?) where set.tracksDuration: return value
        case (nil, nil) where set.tracksDuration: return dash
        case (nil, _): return reps.map { String(localized: "\($0) rép.", bundle: bundle(locale)) } ?? dash
        }
    }

    // MARK: VoiceOver

    /// « Développé couché, série 2 sur 4, 70 kilos, 5 répétitions ».
    public static func spokenSet(
        _ set: WatchSet, weightKg: Double?, reps: Int?, durationSeconds: Int?, unit: WatchWeightUnit = .kg, locale: Locale = .current
    ) -> String {
        let name = set.exerciseName
        let number = set.number
        let count = set.count
        let head = set.kind == .warmup
            ? String(localized: "\(name), échauffement, série \(number) sur \(count)", bundle: bundle(locale))
            : String(localized: "\(name), série \(number) sur \(count)", bundle: bundle(locale))
        var parts = [head]
        switch set.load {
        case .external:
            parts.append(weightKg.map { weightSpoken($0, unit: unit, locale: locale) }
                ?? String(localized: "charge à renseigner", bundle: bundle(locale)))
        case .bodyweight:
            if let kg = weightKg, kg > 0 {
                let spoken = weightSpoken(kg, unit: unit, locale: locale)
                parts.append(String(localized: "lest de \(spoken)", bundle: bundle(locale)))
            }
        case .assisted:
            if let kg = weightKg, kg > 0 {
                let spoken = weightSpoken(kg, unit: unit, locale: locale)
                parts.append(String(localized: "assistance de \(spoken)", bundle: bundle(locale)))
            }
        }
        if set.tracksDuration {
            let duration = durationSeconds.map { durationSpoken(seconds: $0, locale: locale) }
            parts.append(duration ?? String(localized: "durée à renseigner", bundle: bundle(locale)))
        } else {
            let count = reps.map { repetitions($0, locale: locale) }
            parts.append(count ?? String(localized: "répétitions à renseigner", bundle: bundle(locale)))
        }
        return parts.joined(separator: ", ")
    }

    /// « Valider la série 2 ».
    public static func spokenValidate(_ set: WatchSet, locale: Locale = .current) -> String {
        let number = set.number
        return String(localized: "Valider la série \(number)", bundle: bundle(locale))
    }

    /// « Repos, 1 minute 42 restantes », « Repos, 1 minute restante ».
    public static func spokenRest(remaining: TimeInterval, locale: Locale = .current) -> String {
        let seconds = max(0, Int(remaining.rounded()))
        let duration = durationSpoken(seconds: seconds, locale: locale)
        let singular = seconds <= 1 || seconds == 60
        return singular
            ? String(localized: "Repos, \(duration) restante", bundle: bundle(locale))
            : String(localized: "Repos, \(duration) restantes", bundle: bundle(locale))
    }

    /// « Repos terminé. Développé couché, série 3 » ; `nextSet` est le texte de la série suivante.
    public static func restEndedAnnouncement(nextSet: String?, locale: Locale = .current) -> String {
        guard let nextSet else { return String(localized: "Repos terminé", bundle: bundle(locale)) }
        return String(localized: "Repos terminé. \(nextSet)", bundle: bundle(locale))
    }

    // MARK: Messages fixes

    public static var setValidated: String { setValidated(in: .current) }
    public static func setValidated(in locale: Locale) -> String { String(localized: "Série validée", bundle: bundle(locale)) }
    public static var unreachable: String { unreachable(in: .current) }
    public static func unreachable(in locale: Locale) -> String { String(localized: "iPhone injoignable", bundle: bundle(locale)) }
    public static var notSent: String { notSent(in: .current) }
    public static func notSent(in locale: Locale) -> String { String(localized: "Non envoyé", bundle: bundle(locale)) }
    public static var noSession: String { noSession(in: .current) }
    public static func noSession(in locale: Locale) -> String { String(localized: "Aucune séance en cours", bundle: bundle(locale)) }
    public static var startOnPhone: String { startOnPhone(in: .current) }
    public static func startOnPhone(in locale: Locale) -> String {
        String(localized: "Démarre ta séance sur l'iPhone", bundle: bundle(locale))
    }
    public static var allSetsDone: String { allSetsDone(in: .current) }
    public static func allSetsDone(in locale: Locale) -> String {
        String(localized: "Toutes les séries sont faites", bundle: bundle(locale))
    }
    public static var finishOnPhone: String { finishOnPhone(in: .current) }
    public static func finishOnPhone(in locale: Locale) -> String {
        String(localized: "Termine la séance sur l'iPhone", bundle: bundle(locale))
    }
    public static var sessionWaitingOnPhone: String { sessionWaitingOnPhone(in: .current) }
    public static func sessionWaitingOnPhone(in locale: Locale) -> String {
        String(localized: "Séance en attente sur l'iPhone", bundle: bundle(locale))
    }
    public static var updateBothApps: String { updateBothApps(in: .current) }
    public static func updateBothApps(in locale: Locale) -> String {
        String(localized: "Mets Pulse à jour sur tes deux appareils", bundle: bundle(locale))
    }

    // MARK: Briques

    /// Le catalogue dans la langue de `locale` (et non celle du processus), pour que les tests et les aperçus la choisissent : français,
    /// sinon anglais. Sans dossier de langue (outil sans ressources), le paquet tel quel.
    static func bundle(_ locale: Locale) -> Bundle {
        let language = locale.language.languageCode == .french ? "fr" : "en"
        return Bundle.module.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .module
    }

    private static func joined(_ load: String, _ value: String, locale: Locale) -> String {
        String(localized: "\(load) × \(value)", bundle: bundle(locale))
    }

    /// « 70 kg », « +10 kg », « −20 kg », « 135 lb » ; nil sans charge à montrer (lest ou assistance nul), « — kg » si elle manque.
    static func loadText(_ set: WatchSet, weightKg: Double?, unit: WatchWeightUnit, locale: Locale) -> String? {
        let number: (Double) -> String = { weightNumber($0, unit: unit, locale: locale, grouped: false) }
        let symbol = unit.rawValue
        switch set.load {
        case .external: return "\(weightKg.map(number) ?? dash) \(symbol)"
        case .bodyweight: return (weightKg ?? 0) > 0 ? "+\(number(weightKg ?? 0)) \(symbol)" : nil
        case .assisted: return (weightKg ?? 0) > 0 ? "−\(number(weightKg ?? 0)) \(symbol)" : nil
        }
    }

    /// Un poids en kilos, dans l'unité affichée, sans symbole. En livres, ramené au quart ou au dixième comme `PulseUnits`.
    static func weightNumber(_ kilograms: Double, unit: WatchWeightUnit, locale: Locale, grouped: Bool) -> String {
        let value = unit == .kg ? kilograms : WatchCrownStepper.snappedPounds(kilograms * WatchCrownStepper.poundsPerKilogram)
        return value.formatted(.number.locale(locale).grouping(grouped ? .automatic : .never).precision(.fractionLength(0...2)))
    }

    /// « 1 kilo », « 70 kilos », « 12 450 kilos », « 135 livres » : le pluriel commence à 2 (français) d'après la valeur arrondie telle
    /// qu'elle est dite, les milliers sont séparés par une espace fine insécable (comme `LiveSessionText.kilosSpoken`).
    static func weightSpoken(_ kilograms: Double, unit: WatchWeightUnit, locale: Locale) -> String {
        let value = unit == .kg ? kilograms : WatchCrownStepper.snappedPounds(kilograms * WatchCrownStepper.poundsPerKilogram)
        let text = value.formatted(.number.locale(locale).grouping(.automatic).precision(.fractionLength(0...2)))
        let singular = takesSingular((value * 100).rounded() / 100, locale: locale)
        switch unit {
        case .kg:
            return String(localized: singular ? "\(text) kilo" : "\(text) kilos", bundle: bundle(locale))
        case .lb:
            return String(localized: singular ? "\(text) livre" : "\(text) livres", bundle: bundle(locale))
        }
    }

    /// Miroir de `PulseLocale.takesSingular` : en français sous 2, en anglais seulement pour 1.
    private static func takesSingular(_ value: Double, locale: Locale) -> Bool {
        locale.language.languageCode == .french ? abs(value) < 2 : abs(value) == 1
    }

    /// « 1 répétition », « 8 répétitions » : le singulier jusqu'à 1.
    static func repetitions(_ count: Int, locale: Locale) -> String {
        String(localized: count <= 1 ? "\(count) répétition" : "\(count) répétitions", bundle: bundle(locale))
    }

    /// « 45 secondes », « 1 minute », « 1 minute 30 », « 2 minutes 5 » (miroir de `SetDurationText.spoken`).
    static func durationSpoken(seconds: Int, locale: Locale) -> String {
        let total = max(0, seconds)
        let minutes = total / 60
        let rest = total % 60
        guard minutes > 0 else {
            return String(localized: rest <= 1 ? "\(rest) seconde" : "\(rest) secondes", bundle: bundle(locale))
        }
        let minutesText = String(localized: minutes == 1 ? "1 minute" : "\(minutes) minutes", bundle: bundle(locale))
        return rest == 0 ? minutesText : String(localized: "\(minutesText) \(rest)", bundle: bundle(locale))
    }
}
