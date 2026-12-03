import Foundation

// Les textes des écrans de la montre (spec V2c §4.1, §4.3 à §4.5 et §7) : titres, boutons, bandeaux, valeurs une à une et leurs
// étiquettes VoiceOver. Les vues de la cible PulseWatch ne prennent leurs textes qu'ici.
extension WatchSessionText {
    // MARK: Titres et boutons

    public static var sessionEnded: String { sessionEnded(in: .current) }
    public static func sessionEnded(in locale: Locale) -> String { String(localized: "Séance terminée", bundle: bundle(locale)) }
    public static var rest: String { rest(in: .current) }
    public static func rest(in locale: Locale) -> String { String(localized: "Repos", bundle: bundle(locale)) }
    public static var next: String { next(in: .current) }
    public static func next(in locale: Locale) -> String { String(localized: "Ensuite", bundle: bundle(locale)) }
    public static var validate: String { validate(in: .current) }
    public static func validate(in locale: Locale) -> String { String(localized: "Valider", bundle: bundle(locale)) }
    public static var sending: String { sending(in: .current) }
    public static func sending(in locale: Locale) -> String { String(localized: "Envoi…", bundle: bundle(locale)) }
    public static var skip: String { skip(in: .current) }
    public static func skip(in locale: Locale) -> String { String(localized: "Passer", bundle: bundle(locale)) }
    public static var spokenSkip: String { spokenSkip(in: .current) }
    public static func spokenSkip(in locale: Locale) -> String { String(localized: "Passer le repos", bundle: bundle(locale)) }
    /// « −30 », écrit sur le bouton ; « Retirer 30 secondes de repos » pour VoiceOver.
    public static let minus30 = "\u{2212}30"
    public static let plus30 = "+30"
    public static var spokenMinus30: String { spokenMinus30(in: .current) }
    public static func spokenMinus30(in locale: Locale) -> String {
        String(localized: "Retirer 30 secondes de repos", bundle: bundle(locale))
    }
    public static var spokenPlus30: String { spokenPlus30(in: .current) }
    public static func spokenPlus30(in locale: Locale) -> String {
        String(localized: "Ajouter 30 secondes de repos", bundle: bundle(locale))
    }

    /// « fin à 18:42 » : l'heure de fin du repos, sur l'écran toujours allumé (§4.3).
    public static func restEndsAt(_ date: Date, locale: Locale = .current) -> String {
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        return String(localized: "fin à \(time)", bundle: bundle(locale))
    }

    // MARK: Santé et lien

    /// L'écran d'explication avant la demande système (§4.1) : une phrase.
    public static var healthExplanation: String { healthExplanation(in: .current) }
    public static func healthExplanation(in locale: Locale) -> String {
        String(localized: "Pulse lit ta fréquence cardiaque et enregistre ta séance dans Santé.", bundle: bundle(locale))
    }
    public static var healthContinue: String { healthContinue(in: .current) }
    public static func healthContinue(in locale: Locale) -> String { String(localized: "Continuer", bundle: bundle(locale)) }
    /// Santé refusée : la montre ne vit qu'écran allumé (§4.1), l'écran le dit en une ligne.
    public static var healthDenied: String { healthDenied(in: .current) }
    public static func healthDenied(in locale: Locale) -> String {
        String(localized: "Sans Santé, la montre ne vibre pas poignet baissé", bundle: bundle(locale))
    }
    /// Sous « iPhone injoignable » : pourquoi les commandes sont grisées (§4.4).
    public static var unreachableReason: String { unreachableReason(in: .current) }
    public static func unreachableReason(in locale: Locale) -> String {
        String(localized: "Rapproche-toi de ton iPhone pour envoyer", bundle: bundle(locale))
    }

    // MARK: FC et durée

    /// « ♥ 128 ».
    public static func heartRate(_ bpm: Double, locale: Locale = .current) -> String {
        "\u{2665} \(Int(bpm.rounded()).formatted(.number.locale(locale).grouping(.never)))"
    }

    /// « Fréquence cardiaque, 128 battements par minute ».
    public static func spokenHeartRate(_ bpm: Double, locale: Locale = .current) -> String {
        let value = Int(bpm.rounded())
        return String(localized: "Fréquence cardiaque, \(value) battements par minute", bundle: bundle(locale))
    }

    public static var sessionDuration: String { sessionDuration(in: .current) }
    public static func sessionDuration(in locale: Locale) -> String { String(localized: "Durée de la séance", bundle: bundle(locale)) }

    // MARK: Valeurs une à une

    /// Indice VoiceOver d'une valeur que l'iPhone propose, pas encore modifiée.
    public static var proposedHint: String { proposedHint(in: .current) }
    public static func proposedHint(in locale: Locale) -> String { String(localized: "Proposé par l'iPhone", bundle: bundle(locale)) }

    /// « Charge », « Lest », « Assistance », « Répétitions », « Durée » : l'étiquette VoiceOver d'une valeur réglable.
    public static func fieldName(_ field: WatchValueField, in set: WatchSet, locale: Locale = .current) -> String {
        switch field {
        case .weight:
            switch set.load {
            case .external: String(localized: "Charge", bundle: bundle(locale))
            case .bodyweight: String(localized: "Lest", bundle: bundle(locale))
            case .assisted: String(localized: "Assistance", bundle: bundle(locale))
            }
        case .reps: String(localized: "Répétitions", bundle: bundle(locale))
        case .duration: String(localized: "Durée", bundle: bundle(locale))
        }
    }

    /// Une valeur écrite seule : « 70 kg », « +0 kg », « −20 kg », « 5 », « 45 s » ; « — » quand elle manque (« — kg » pour la charge).
    public static func fieldText(
        _ field: WatchValueField, in set: WatchSet, weightKg: Double?, reps: Int?, durationSeconds: Int?,
        unit: WatchWeightUnit = .kg, locale: Locale = .current
    ) -> String {
        switch field {
        case .weight:
            let number: (Double) -> String = { weightNumber($0, unit: unit, locale: locale, grouped: false) }
            let symbol = unit.rawValue
            switch set.load {
            case .external: return "\(weightKg.map(number) ?? dash) \(symbol)"
            case .bodyweight: return "+\(number(weightKg ?? 0)) \(symbol)"
            case .assisted: return "\u{2212}\(number(weightKg ?? 0)) \(symbol)"
            }
        case .reps:
            return reps.map { "\($0)" } ?? dash
        case .duration:
            return durationSeconds.map { String(localized: "\($0) s", bundle: bundle(locale)) } ?? dash
        }
    }

    /// La valeur dite par VoiceOver : « 70 kilos », « 0 kilo », « 5 répétitions », « 45 secondes », « à renseigner ».
    public static func spokenFieldValue(
        _ field: WatchValueField, in set: WatchSet, weightKg: Double?, reps: Int?, durationSeconds: Int?,
        unit: WatchWeightUnit = .kg, locale: Locale = .current
    ) -> String {
        let missing = String(localized: "à renseigner", bundle: bundle(locale))
        switch field {
        case .weight:
            if let weightKg { return weightSpoken(weightKg, unit: unit, locale: locale) }
            return set.load == .external ? missing : weightSpoken(0, unit: unit, locale: locale)
        case .reps:
            return reps.map { repetitions($0, locale: locale) } ?? missing
        case .duration:
            return durationSeconds.map { durationSpoken(seconds: $0, locale: locale) } ?? missing
        }
    }
}
