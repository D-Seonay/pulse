import Foundation
import PulseDomain

/// La VO2 max moyenne par âge et par sexe, à laquelle l'âge de forme compare celle de la personne.
///
/// Source : registre FRIEND (Kaminsky et al., « Reference Standards for Cardiorespiratory Fitness Measured With Cardiopulmonary
/// Exercise Testing », Mayo Clinic Proceedings, 2015), tests sur tapis, États-Unis. VO2 max moyenne en mL/kg/min par décennie :
///
///     Âge      Hommes   Femmes
///     20–29    47,6     37,6
///     30–39    43,0     30,9
///     40–49    38,8     27,9
///     50–59    33,8     24,2
///     60–69    29,4     20,7
///     70–79    25,8     18,3
///
/// Chaque moyenne est posée au milieu de sa décennie (25, 35… 75 ans) ; la courbe est linéaire entre deux milieux et se prolonge
/// au-delà des extrémités avec la pente du dernier segment. Sexe non précisé : la moyenne des deux courbes.
public enum FitnessAgeReference {
    static let midpoints: [Double] = [25, 35, 45, 55, 65, 75]
    static let men: [Double] = [47.6, 43.0, 38.8, 33.8, 29.4, 25.8]
    static let women: [Double] = [37.6, 30.9, 27.9, 24.2, 20.7, 18.3]

    /// Les valeurs de la courbe aux milieux de décennie.
    static func values(for sex: Sex) -> [Double] {
        switch sex {
        case .male: men
        case .female: women
        case .unspecified: zip(men, women).map { ($0 + $1) / 2 }
        }
    }

    /// La VO2 max moyenne à cet âge, en mL/kg/min.
    public static func vo2Max(atAge age: Double, sex: Sex) -> Double {
        let values = values(for: sex)
        let index = segment(containing: age, in: midpoints, ascending: true)
        let slope = (values[index + 1] - values[index]) / (midpoints[index + 1] - midpoints[index])
        return values[index] + (age - midpoints[index]) * slope
    }

    /// L'âge auquel la courbe vaut cette VO2 max, sans arrondi ni borne.
    public static func age(forVO2Max vo2Max: Double, sex: Sex) -> Double {
        let values = values(for: sex)
        let index = segment(containing: vo2Max, in: values, ascending: false)
        let yearsPerUnit = (midpoints[index + 1] - midpoints[index]) / (values[index + 1] - values[index])
        return midpoints[index] + (vo2Max - values[index]) * yearsPerUnit
    }

    /// L'indice du segment `[index, index + 1]` qui contient `value` ; le premier ou le dernier quand elle est hors de la courbe.
    private static func segment(containing value: Double, in knots: [Double], ascending: Bool) -> Int {
        let last = knots.count - 2
        for index in 0..<last where ascending ? value < knots[index + 1] : value > knots[index + 1] {
            return index
        }
        return last
    }
}

/// Un âge de forme : l'âge auquel la VO2 max moyenne vaut celle de la personne, arrondi à l'année et borné entre 20 et 80 ans.
/// Un repère d'entraînement, pas un avis médical.
public struct FitnessAge: Sendable, Equatable {
    /// La borne atteinte : l'âge se dit alors « 20 ans ou moins » ou « 80 ans ou plus », sans précision inventée.
    public enum Bound: Sendable, Equatable {
        case lower
        case upper
    }

    public static let range = 20...80

    public var years: Int
    public var bound: Bound?

    public init(years: Int, bound: Bound? = nil) {
        self.years = years
        self.bound = bound
    }

    public init(vo2Max: Double, sex: Sex) {
        let exact = FitnessAgeReference.age(forVO2Max: vo2Max, sex: sex)
        let lower = Self.range.lowerBound
        let upper = Self.range.upperBound
        if exact.isNaN || exact >= Double(upper) - 0.5 {
            // Une valeur illisible ne peut pas arriver ici (`FitnessAgeCalculator` l'écarte) ; elle vaut la borne haute.
            self.init(years: upper, bound: .upper)
        } else if exact < Double(lower) + 0.5 {
            self.init(years: lower, bound: .lower)
        } else {
            self.init(years: Int(exact.rounded()))
        }
    }
}

/// L'âge de forme d'une personne et ce qui l'explique.
public struct FitnessAgeEstimate: Sendable, Equatable {
    public var age: FitnessAge
    /// Le sexe de la courbe de référence ; `.unspecified` : la moyenne des deux courbes.
    public var sex: Sex
    /// La VO2 max retenue : la médiane des mesures des 90 derniers jours, en mL/kg/min.
    public var vo2Max: Double
    /// La date de la dernière mesure retenue.
    public var measuredAt: Date
    public var sampleCount: Int
    /// L'âge civil ; `nil` sans date de naissance.
    public var chronologicalAge: Int?
    /// Âge de forme − âge civil. `nil` sans date de naissance, ou quand la borne atteinte ne permet pas de le dire (« 20 ans ou
    /// moins » à 19 ans). Avec une borne, c'est un minimum : « au moins 14 ans de moins ».
    public var gap: Int?
    /// La VO2 max moyenne des gens de son âge et de son sexe ; `nil` sans date de naissance.
    public var referenceVO2Max: Double?
    /// Âge de forme d'aujourd'hui − celui des 90 jours d'avant ; `nil` quand la comparaison ne tient pas (moins de deux mesures
    /// d'un côté, dernières mesures à moins de 30 jours l'une de l'autre) ou si l'un des deux âges touche une borne.
    public var change: Int?

    public init(age: FitnessAge, sex: Sex, vo2Max: Double, measuredAt: Date, sampleCount: Int, chronologicalAge: Int? = nil,
                gap: Int? = nil, referenceVO2Max: Double? = nil, change: Int? = nil) {
        self.age = age
        self.sex = sex
        self.vo2Max = vo2Max
        self.measuredAt = measuredAt
        self.sampleCount = sampleCount
        self.chronologicalAge = chronologicalAge
        self.gap = gap
        self.referenceVO2Max = referenceVO2Max
        self.change = change
    }
}

/// Calcule l'âge de forme depuis les mesures de VO2 max d'Apple Santé (l'Apple Watch en écrit peu : quelques-unes par mois).
public enum FitnessAgeCalculator {
    /// La fenêtre des mesures retenues, et celle d'avant pour l'évolution.
    public static let windowDays = 90

    /// `nil` sans mesure utilisable sur les 90 derniers jours.
    public static func estimate(samples: [TimedSample], sex: Sex, birthDate: Date?, now: Date,
                                calendar: Calendar) -> FitnessAgeEstimate? {
        let usable = samples.filter { $0.value.isFinite && $0.value > 0 && $0.date <= now }
        guard let recentStart = calendar.date(byAdding: .day, value: -windowDays, to: now),
              let previousStart = calendar.date(byAdding: .day, value: -2 * windowDays, to: now) else { return nil }
        let recent = usable.filter { $0.date > recentStart }
        guard let vo2Max = median(recent.map(\.value)), let measuredAt = recent.map(\.date).max() else { return nil }
        let age = FitnessAge(vo2Max: vo2Max, sex: sex)

        var estimate = FitnessAgeEstimate(age: age, sex: sex, vo2Max: vo2Max, measuredAt: measuredAt, sampleCount: recent.count)
        if let years = birthDate.flatMap({ chronologicalAge(birthDate: $0, now: now, calendar: calendar) }) {
            estimate.chronologicalAge = years
            estimate.gap = gap(age: age, chronologicalAge: years)
            let range = FitnessAge.range
            estimate.referenceVO2Max = FitnessAgeReference.vo2Max(
                atAge: Double(min(max(years, range.lowerBound), range.upperBound)), sex: sex)
        }
        let previous = usable.filter { $0.date > previousStart && $0.date <= recentStart }
        estimate.change = change(from: previous, to: recent, age: age, sex: sex, calendar: calendar)
        return estimate
    }

    /// Le nombre de mesures qu'il faut dans chaque fenêtre pour donner une évolution, et l'écart minimal, en jours, entre la
    /// dernière mesure de l'ancienne fenêtre et la dernière de la fenêtre courante.
    public static let changeMinimumSamples = 2
    public static let changeMinimumDays = 30

    /// Âge d'aujourd'hui − âge des 90 jours d'avant. `nil` quand la comparaison ne tient pas : moins de deux mesures d'un côté
    /// (0,1 mL/kg/min pèse jusqu'à 0,4 an : une mesure seule ferait bouger l'âge par simple arrondi), moins de 30 jours entre
    /// les dernières mesures des deux fenêtres (deux relevés voisins de part et d'autre de la limite ne sont pas « il y a
    /// trois mois »), ou un âge qui touche une borne.
    private static func change(from previous: [TimedSample], to recent: [TimedSample], age: FitnessAge, sex: Sex,
                               calendar: Calendar) -> Int? {
        guard previous.count >= changeMinimumSamples, recent.count >= changeMinimumSamples,
              let before = median(previous.map(\.value)).map({ FitnessAge(vo2Max: $0, sex: sex) }),
              before.bound == nil, age.bound == nil,
              let lastBefore = previous.map(\.date).max(), let last = recent.map(\.date).max(),
              let earliest = calendar.date(byAdding: .day, value: changeMinimumDays, to: lastBefore), last >= earliest else { return nil }
        return age.years - before.years
    }

    /// L'âge civil en années révolues : il augmente le jour de l'anniversaire. Une personne née un 29 février a un an de plus
    /// le 1er mars des années communes (le calcul de Foundation le lui donnerait dès le 28 février). `nil` pour une date de
    /// naissance dans le futur.
    public static func chronologicalAge(birthDate: Date, now: Date, calendar: Calendar) -> Int? {
        let birth = calendar.dateComponents([.year, .month, .day], from: birthDate)
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        guard let birthYear = birth.year, let birthMonth = birth.month, let birthDay = birth.day,
              let year = today.year, let month = today.month, let day = today.day else { return nil }
        let hadBirthday = (month, day) >= (birthMonth, birthDay)
        let years = year - birthYear - (hadBirthday ? 0 : 1)
        return years >= 0 ? years : nil
    }

    private static func gap(age: FitnessAge, chronologicalAge: Int) -> Int? {
        let gap = age.years - chronologicalAge
        switch age.bound {
        case nil: return gap
        case .lower: return gap < 0 ? gap : nil
        case .upper: return gap > 0 ? gap : nil
        }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
