import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine

/// Les textes de l'âge de forme : la carte de la vue Biométrie et son détail. Un repère d'entraînement : jamais d'« âge
/// biologique », d'« âge du cœur » ni rien qui ressemble à un diagnostic.
enum FitnessAgeText {
    static var title: String { String(localized: "Âge de forme", bundle: .module) }
    static var disclaimer: String { String(localized: "Repère d'entraînement, pas un avis médical.", bundle: .module) }

    // MARK: - Carte

    /// « 32 ans », « 20 ans ou moins », « 80 ans ou plus ».
    static func age(_ age: FitnessAge) -> String {
        switch age.bound {
        case nil: String(localized: "\(age.years) ans", bundle: .module)
        case .lower: String(localized: "\(age.years) ans ou moins", bundle: .module)
        case .upper: String(localized: "\(age.years) ans ou plus", bundle: .module)
        }
    }

    /// Le nombre et son unité, pour la carte : « 32 » en grand, « ans » en petit ; « 20 » et « ans ou moins ». L'unité est ce qui
    /// suit le nombre dans le texte de `age`, pluriel du catalogue compris ; si une langue ne commençait pas par le nombre, le
    /// texte entier resterait en grand.
    static func ageParts(_ age: FitnessAge) -> (number: String, unit: String) {
        let full = self.age(age)
        let number = "\(age.years)"
        guard full.hasPrefix(number) else { return (full, "") }
        return (number, full.dropFirst(number.count).trimmingCharacters(in: .whitespaces))
    }

    /// « 4 ans de moins que ton âge », « 2 ans de plus que ton âge », « C'est ton âge » ; « au moins… » quand l'âge touche une borne.
    /// `nil` sans date de naissance, ou quand la borne ne permet pas de le dire.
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

    /// L'écart sur deux lignes, à droite du chiffre : « 4 ans de moins » / « que ton âge ». « C'est ton âge » tient en une ligne ;
    /// vide sans écart à dire. Les deux lignes mises bout à bout redonnent la phrase de `gap`.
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

    /// « Ton âge, 36 ans » : la légende de l'anneau.
    static func ownAgeLegend(years: Int) -> String {
        String(localized: "Ton âge, \(years) ans", bundle: .module)
    }

    /// Les réserves de la carte, seulement quand elles changent la lecture du chiffre : une seule mesure, un sexe non précisé.
    static func reserves(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> [String] {
        var reserves: [String] = []
        if estimate.sampleCount == 1 {
            let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
            // « 8 sept. » finit déjà par un point : la phrase ne le double pas.
            let single = String(localized: "Une seule mesure, le \(date)", bundle: .module)
            let next = String(localized: "Le chiffre se précisera avec les prochaines sorties.", bundle: .module)
            reserves.append(single.hasSuffix(".") ? "\(single) \(next)" : "\(single). \(next)")
        }
        if estimate.sex == .unspecified { reserves.append(unspecifiedSexNote) }
        return reserves
    }

    /// « 1 an de moins qu'il y a trois mois » ; `nil` sans mesure entre 90 et 180 jours en arrière.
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

    /// « 1 mesure, le 8 sept. », « 6 mesures, la dernière le 2 déc. » : ce sur quoi repose le chiffre.
    static func basis(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
        return estimate.sampleCount == 1
            ? String(localized: "1 mesure, le \(date)", bundle: .module)
            : String(localized: "\(estimate.sampleCount) mesures, la dernière le \(date)", bundle: .module)
    }

    /// Sans sexe dans le profil, l'âge est comparé à la moyenne des deux courbes : l'écart avec la courbe d'un sexe est grand.
    static var unspecifiedSexNote: String {
        String(localized: "Hommes et femmes confondus : précise ton sexe dans ton profil pour un repère plus juste.", bundle: .module)
    }

    /// Les lignes sous le chiffre : l'écart (ou l'invitation à renseigner la date de naissance), l'évolution, les mesures
    /// retenues, puis la réserve sur le sexe quand le profil ne le précise pas.
    static func details(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> [String] {
        let first = estimate.chronologicalAge == nil ? birthDateInvite : gap(estimate)
        let sexNote = estimate.sex == .unspecified ? unspecifiedSexNote : nil
        return [first, change(estimate), basis(estimate, calendar: calendar, today: today), sexNote].compactMap { $0 }
    }

    /// Ce que VoiceOver dit de la carte, d'une phrase : le titre, le chiffre, l'écart, l'évolution, les mesures et la mention.
    static func spoken(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        ([title, age(estimate.age)] + details(estimate, calendar: calendar, today: today) + [disclaimer]).joined(separator: ", ")
    }

    static var emptyTitle: String { String(localized: "Pas encore d'âge de forme", bundle: .module) }
    static var authorizationReason: String {
        String(localized: "Pulse le calcule à partir de la VO2 max d'Apple Santé. Autorise sa lecture pour l'afficher.", bundle: .module)
    }
    static var authorize: String { String(localized: "Autoriser la VO2 max", bundle: .module) }
    /// Apple Santé jamais demandé : la feuille d'iOS montrera tous les types lus, pas la seule VO2 max.
    static var healthAccessReason: String {
        String(localized: "Pulse le calcule à partir de la VO2 max d'Apple Santé. Connecte Apple Santé pour l'afficher.", bundle: .module)
    }
    static var connectHealth: String { String(localized: "Connecter Apple Santé", bundle: .module) }
    static var noMeasurement: String { String(localized: "Aucune mesure de VO2 max sur les 90 derniers jours.", bundle: .module) }
    /// Sur la carte, sous les puces de période de Stats : le chiffre vient des 90 derniers jours (`FitnessAge.windowDays`), pas
    /// de la période choisie.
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

    // MARK: - Détail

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

    /// « Médiane de 13 mesures sur 90 jours. Dernière mesure le 3 déc. » ; « 1 mesure sur 90 jours, le 3 déc. ».
    static func measures(_ estimate: FitnessAgeEstimate, calendar: Calendar, today: Date) -> String {
        let date = StatsText.shortDate(estimate.measuredAt, calendar: calendar, today: today)
        return estimate.sampleCount == 1
            ? String(localized: "1 mesure sur 90 jours, le \(date)", bundle: .module)
            : String(localized: "Médiane de \(estimate.sampleCount) mesures sur 90 jours. Dernière mesure le \(date)", bundle: .module)
    }

    /// « Moyenne des hommes de 36 ans » ; hors de 20–80 ans, la valeur est celle de la borne et la légende le dit (« de 20 ans
    /// ou moins », « de 80 ans ou plus »). `nil` sans date de naissance.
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

    /// Le calcul en clair. Sans sexe dans le profil, la référence est la moyenne des hommes et des femmes.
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

/// L'échelle de la carte : 31 points de 20 à 80 ans, un tous les deux ans. Pleins jusqu'à l'âge de forme compris, l'âge réel
/// en anneau quand il est sur l'échelle.
enum FitnessAgeScale {
    static let step = 2

    /// L'âge réel à montrer en anneau et dans la légende : `nil` sans date de naissance ou hors de 20 à 80 ans.
    static func ownAge(_ estimate: FitnessAgeEstimate) -> Int? {
        estimate.chronologicalAge.flatMap { FitnessAge.range.contains($0) ? $0 : nil }
    }

    /// « 20 ans ou moins » : le premier point seul ; « 80 ans ou plus » : toute la rangée.
    static func dots(_ estimate: FitnessAgeEstimate) -> [DotScaleDot] {
        DotScaleGeometry.dots(filledThrough: estimate.age.years, marker: ownAge(estimate), range: FitnessAge.range, step: step)
    }

    /// « 20 », « 40 », « 60 », « 80 ans », sous les 1er, 11e, 21e et 31e points.
    static var labels: [DotScaleLabel] {
        let range = FitnessAge.range
        return stride(from: range.lowerBound, through: range.upperBound, by: 20).map { years in
            DotScaleLabel(index: DotScaleGeometry.index(of: years, range: range, step: step),
                          text: years == range.upperBound ? String(localized: "\(years) ans", bundle: .module) : "\(years)")
        }
    }
}
