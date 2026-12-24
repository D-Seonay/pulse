import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine

/// The texts of the fitness age: the card of the Biometrics view and its detail screen. A training marker: never a
/// « âge biologique », an « âge du cœur » or anything that looks like a diagnosis.
enum FitnessAgeText {
    static var title: String { String(localized: "Âge de forme", bundle: .module) }
    static var disclaimer: String { String(localized: "Repère d'entraînement, pas un avis médical.", bundle: .module) }

    // MARK: - Card

    /// « 32 ans », « 20 ans ou moins », « 80 ans ou plus ».
    static func age(_ age: FitnessAge) -> String {
        switch age.bound {
        case nil: String(localized: "\(age.years) ans", bundle: .module)
        case .lower: String(localized: "\(age.years) ans ou moins", bundle: .module)
        case .upper: String(localized: "\(age.years) ans ou plus", bundle: .module)
        }
    }

    /// The number and its unit, for the card: « 32 » big, « ans » small; « 20 » and « ans ou moins ». The unit is what
    /// follows the number in the text of `age`, catalog plural included; if a language did not start with the number, the
    /// whole text would stay big.
    static func ageParts(_ age: FitnessAge) -> (number: String, unit: String) {
        let full = self.age(age)
        let number = "\(age.years)"
        guard full.hasPrefix(number) else { return (full, "") }
        return (number, full.dropFirst(number.count).trimmingCharacters(in: .whitespaces))
    }

    /// « 4 ans de moins que ton âge », « 2 ans de plus que ton âge », « C'est ton âge »; « au moins… » when the age hits a bound.
    /// `nil` without a birth date, or when the bound does not allow saying it.
    static func gap(_ estimate: FitnessAgeEstimate) -> String? {
        guard let gap = estimate.gap else { return nil }
        let years = abs(gap)
        let bounded = estimate.age.bound != nil
        if gap < 0 {
            return bounded ? String(localized: "au moins \(years) ans de moins que ton âge", bundle: .module)
                : String(localized: "\(years) ans de moins que ton âge", bundle: .module)
        }
        if gap > 0 {
            return bounded ? String(localized: "au moins \(years) ans de plus que ton âge", bundle: .module)
                : String(localized: "\(years) ans de plus que ton âge", bundle: .module)
        }
        return String(localized: "C'est ton âge", bundle: .module)
    }

    /// The gap on two lines, to the right of the figure: « 4 ans de moins » / « que ton âge ». « C'est ton âge » fits on one line;
    /// empty without a gap to say. The two lines put end to end give back the sentence of `gap`.
    static func gapLines(_ estimate: FitnessAgeEstimate) -> [String] {
        guard let gap = estimate.gap else { return [] }
        guard gap != 0 else { return [String(localized: "C'est ton âge", bundle: .module)] }
        let years = abs(gap)
        let bounded = estimate.age.bound != nil
        let first: String
        if gap < 0 {
            first = bounded ? String(localized: "au moins \(years) ans de moins", bundle: .module)
                : String(localized: "\(years) ans de moins", bundle: .module)
        } else {
            first = bounded ? String(localized: "au moins \(years) ans de plus", bundle: .module)
                : String(localized: "\(years) ans de plus", bundle: .module)
        }
        return [first, String(localized: "que ton âge", bundle: .module)]
    }

    /// « Ton âge, 36 ans »: the legend of the ring.
    static func ownAgeLegend(years: Int) -> String {
        String(localized: "Ton âge, \(years) ans", bundle: .module)
    }

    /// The caveats of the card, only when they change how the figure reads: a single measurement, an unspecified sex.
    static func reserves(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> [String] {
        var reserves: [String] = []
        if estimate.sampleCount == 1 {
            let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
            // « 8 sept. » already ends with a period: the sentence does not double it.
            let single = String(localized: "Une seule mesure, le \(date)", bundle: .module)
            let next = String(localized: "Le chiffre se précisera avec les prochaines sorties.", bundle: .module)
            reserves.append(single.hasSuffix(".") ? "\(single) \(next)" : "\(single). \(next)")
        }
        if estimate.sex == .unspecified { reserves.append(unspecifiedSexNote) }
        return reserves
    }

    /// « 1 an de moins qu'il y a trois mois »; `nil` without a measurement between 90 and 180 days back.
    static func change(_ estimate: FitnessAgeEstimate) -> String? {
        guard let change = estimate.change else { return nil }
        let years = abs(change)
        if change < 0 { return String(localized: "\(years) ans de moins qu'il y a trois mois", bundle: .module) }
        if change > 0 { return String(localized: "\(years) ans de plus qu'il y a trois mois", bundle: .module) }
        return String(localized: "comme il y a trois mois", bundle: .module)
    }

    static var birthDateInvite: String {
        String(localized: "Renseigne ta date de naissance dans les paramètres de ton profil pour comparer avec ton âge.", bundle: .module)
    }

    /// « 1 mesure, le 8 sept. », « 6 mesures, la dernière le 2 déc. »: what the figure rests on.
    static func basis(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
        return estimate.sampleCount == 1
            ? String(localized: "1 mesure, le \(date)", bundle: .module)
            : String(localized: "\(estimate.sampleCount) mesures, la dernière le \(date)", bundle: .module)
    }

    /// Without a sex in the profile, the age is compared to the average of the two curves: the gap with one sex's curve is large.
    static var unspecifiedSexNote: String {
        String(localized: "Hommes et femmes confondus : précise ton sexe dans ton profil pour un repère plus juste.", bundle: .module)
    }

    /// The lines under the figure: the gap (or the invitation to enter the birth date), the change, the measurements
    /// used, then the caveat about sex when the profile does not specify it.
    static func details(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> [String] {
        let first = estimate.chronologicalAge == nil ? birthDateInvite : gap(estimate)
        let sexNote = estimate.sex == .unspecified ? unspecifiedSexNote : nil
        return [first, change(estimate), basis(estimate, calendar: calendar, today: today), sexNote].compactMap { $0 }
    }

    /// What VoiceOver says of the card, in one sentence: the title, the figure, the gap, the change, the measurements and the note.
    static func spoken(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        ([title, age(estimate.age)] + details(estimate, calendar: calendar, today: today) + [disclaimer]).joined(separator: ", ")
    }

    static var emptyTitle: String { String(localized: "Pas encore d'âge de forme", bundle: .module) }
    static var authorizationReason: String {
        String(localized: "Pulse le calcule à partir de la VO2 max d'Apple Santé. Autorise sa lecture pour l'afficher.", bundle: .module)
    }
    static var authorize: String { String(localized: "Autoriser la VO2 max", bundle: .module) }
    /// Apple Health never asked: the iOS sheet will show all the types read, not just VO2 max.
    static var healthAccessReason: String {
        String(localized: "Pulse le calcule à partir de la VO2 max d'Apple Santé. Connecte Apple Santé pour l'afficher.", bundle: .module)
    }
    static var connectHealth: String { String(localized: "Connecter Apple Santé", bundle: .module) }
    static var noMeasurement: String { String(localized: "Aucune mesure de VO2 max sur les 90 derniers jours.", bundle: .module) }
    /// On the card, under the period chips of Stats: the figure comes from the last 90 days (`FitnessAge.windowDays`), not
    /// from the chosen period.
    static var periodNote: String {
        String(localized: "Tiré de tes mesures de VO2 max des 90 derniers jours, quelle que soit la période.", bundle: .module)
    }
    static var watchHint: String {
        String(localized: """
        L'Apple Watch estime ta VO2 max pendant une marche, une course ou une randonnée en extérieur d'au moins 20 minutes.
        """, bundle: .module)
    }
    static var accessHint: String {
        String(localized: "Si tu en as fait récemment, vérifie que Pulse peut lire la VO2 max dans Réglages › Santé › Accès aux données.",
               bundle: .module)
    }
    static var failure: String {
        String(localized: "Pulse n'a pas pu lire ta VO2 max dans Apple Santé. Tire l'écran vers le bas pour réessayer.", bundle: .module)
    }
    static var loading: String { String(localized: "Chargement de l'âge de forme", bundle: .module) }
    static var openDetailHint: String { String(localized: "Ouvre le détail du calcul", bundle: .module) }

    // MARK: - Detail

    static var vo2MaxTitle: String { String(localized: "Ta VO2 max", bundle: .module) }
    static var referenceTitle: String { String(localized: "Moyenne à ton âge", bundle: .module) }
    static var methodTitle: String { String(localized: "Comment c'est calculé", bundle: .module) }
    static var whatMovesItTitle: String { String(localized: "Ce qui fait bouger le chiffre", bundle: .module) }

    /// « 44,8 mL/kg/min ».
    static func vo2Max(_ value: Double) -> String {
        "\(PulseFormat.decimal((value * 10).rounded() / 10, maxFractionDigits: 1)) mL/kg/min"
    }

    /// « Courbe de 13 mesures, entre 44,8 et 46,5 »: the VO2 max curve said in words.
    static func curveSpoken(_ samples: [TimedSample]) -> String {
        let values = samples.map(\.value)
        let low = PulseFormat.decimal(((values.min() ?? 0) * 10).rounded() / 10, maxFractionDigits: 1)
        let high = PulseFormat.decimal(((values.max() ?? 0) * 10).rounded() / 10, maxFractionDigits: 1)
        return String(localized: "Courbe de \(samples.count) mesures, entre \(low) et \(high)", bundle: .module)
    }

    static func vo2MaxSpoken(_ value: Double) -> String {
        let number = PulseFormat.decimal((value * 10).rounded() / 10, maxFractionDigits: 1)
        return String(localized: "\(number) millilitres par kilo et par minute", bundle: .module)
    }

    /// « Médiane de 13 mesures sur 90 jours. Dernière mesure le 3 déc. »; « 1 mesure sur 90 jours, le 3 déc. ».
    static func measures(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
        return estimate.sampleCount == 1
            ? String(localized: "1 mesure sur 90 jours, le \(date)", bundle: .module)
            : String(localized: "Médiane de \(estimate.sampleCount) mesures sur 90 jours. Dernière mesure le \(date)", bundle: .module)
    }

    /// « Moyenne des hommes de 36 ans »; outside 20–80 years, the value is that of the bound and the caption says so (« de 20 ans
    /// ou moins », « de 80 ans ou plus »). `nil` without a birth date.
    static func referenceCaption(_ estimate: FitnessAgeEstimate) -> String? {
        guard let years = estimate.chronologicalAge, estimate.referenceVO2Max != nil else { return nil }
        let range = FitnessAge.range
        let shown: FitnessAge = years < range.lowerBound ? FitnessAge(years: range.lowerBound, bound: .lower)
            : years > range.upperBound ? FitnessAge(years: range.upperBound, bound: .upper) : FitnessAge(years: years)
        let ageText = age(shown)
        switch estimate.sex {
        case .male: return String(localized: "Moyenne des hommes de \(ageText)", bundle: .module)
        case .female: return String(localized: "Moyenne des femmes de \(ageText)", bundle: .module)
        case .unspecified: return String(localized: "Moyenne des hommes et des femmes de \(ageText)", bundle: .module)
        }
    }

    /// The calculation in plain words. Without a sex in the profile, the reference is the average of men and women.
    static func method(sex: Sex) -> String {
        let reference = sex == .unspecified
            ? String(localized: """
            Pulse compare ta VO2 max, estimée par l'Apple Watch et lue dans Apple Santé, à la VO2 max moyenne des gens de chaque âge \
            (hommes et femmes confondus : ton profil ne précise pas ton sexe).
            """, bundle: .module)
            : String(localized: """
            Pulse compare ta VO2 max, estimée par l'Apple Watch et lue dans Apple Santé, à la VO2 max moyenne des gens de chaque âge, \
            du même sexe que toi.
            """, bundle: .module)
        let example = String(localized: """
        Si la tienne est celle d'une personne moyenne de 32 ans, ton âge de forme est 32 ans. Il va de 20 à 80 ans : au-delà, \
        Pulse écrit « 20 ans ou moins » ou « 80 ans ou plus ».
        """, bundle: .module)
        return "\(reference) \(example)"
    }

    static var source: String {
        String(localized: """
        Moyennes de référence : registre FRIEND (Kaminsky et al., Mayo Clinic Proceedings, 2015), tests d'effort sur tapis aux \
        États-Unis.
        """, bundle: .module)
    }

    static var whatMovesIt: String {
        String(localized: """
        L'endurance régulière : marcher vite, courir, rouler, nager, semaine après semaine. Le chiffre bouge lentement, sur des \
        semaines : une seule séance ne le change pas.
        """, bundle: .module)
    }
}

/// The scale of the card: 31 dots from 20 to 80 years, one every two years. Filled up to and including the fitness age, the actual age
/// as a ring when it is on the scale.
enum FitnessAgeScale {
    static let step = 2

    /// The actual age to show as a ring and in the legend: `nil` without a birth date or outside 20 to 80.
    static func ownAge(_ estimate: FitnessAgeEstimate) -> Int? {
        estimate.chronologicalAge.flatMap { FitnessAge.range.contains($0) ? $0 : nil }
    }

    /// « 20 ans ou moins »: the first dot alone; « 80 ans ou plus »: the whole row.
    static func dots(_ estimate: FitnessAgeEstimate) -> [DotScaleDot] {
        DotScaleGeometry.dots(filledThrough: estimate.age.years, marker: ownAge(estimate), range: FitnessAge.range, step: step)
    }

    /// « 20 », « 40 », « 60 », « 80 ans », under the 1st, 11th, 21st and 31st dots.
    static var labels: [DotScaleLabel] {
        let range = FitnessAge.range
        return stride(from: range.lowerBound, through: range.upperBound, by: 20).map { years in
            DotScaleLabel(index: DotScaleGeometry.index(of: years, range: range, step: step),
                          text: years == range.upperBound ? String(localized: "\(years) ans", bundle: .module) : "\(years)")
        }
    }
}
