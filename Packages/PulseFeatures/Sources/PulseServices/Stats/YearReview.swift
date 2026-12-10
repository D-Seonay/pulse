import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// « Ton année avec Pulse » : le bilan d'une année civile, page par page. Tout se calcule à la demande depuis les séances, les
/// scores et la VO2 max déjà lus par Pulse ; rien n'est stocké. Chaque partie est `nil` (ou vide) quand ses données manquent :
/// la page correspondante ne s'affiche pas, jamais de « pas assez de données » dans le bilan.
public struct YearReview: Sendable, Equatable {
    /// L'année civile.
    public var year: Int
    /// Le premier jour couvert, à minuit : le 1er janvier, ou le jour de la première séance quand elle tombe dans l'année.
    public var start: Date
    /// Le dernier jour couvert, à minuit : le 31 décembre, ou aujourd'hui tant que l'année n'est pas finie.
    public var end: Date
    /// Vrai quand la première séance tombe après le 1er janvier : le bilan dit « Depuis le 24 novembre », pas « toute l'année ».
    public var startsMidYear: Bool
    /// Vrai une fois l'année finie.
    public var isComplete: Bool
    /// Les séances terminées de l'année : musculation, course et vélo.
    public var sessions: Int
    /// Leur durée totale, en minutes.
    public var minutes: Double
    public var volume: YearVolume?
    public var regularity: YearRegularity
    public var records: YearRecords?
    /// Les trois muscles les plus travaillés, en séries pondérées comme la vue Muscles ; vide sans musculation.
    public var muscles: [MuscleLoad]
    public var body: YearBody?

    public init(year: Int, start: Date, end: Date, startsMidYear: Bool, isComplete: Bool, sessions: Int, minutes: Double,
                volume: YearVolume?, regularity: YearRegularity, records: YearRecords?, muscles: [MuscleLoad], body: YearBody?) {
        self.year = year
        self.start = start
        self.end = end
        self.startsMidYear = startsMidYear
        self.isComplete = isComplete
        self.sessions = sessions
        self.minutes = minutes
        self.volume = volume
        self.regularity = regularity
        self.records = records
        self.muscles = muscles
        self.body = body
    }

    /// Les pages à feuilleter, dans l'ordre : l'introduction et la page de fin toujours, les autres quand elles ont de quoi dire.
    public var pages: [YearReviewPage] {
        var pages: [YearReviewPage] = [.intro]
        if volume != nil { pages.append(.volume) }
        pages.append(.regularity)
        if records != nil { pages.append(.records) }
        if !muscles.isEmpty { pages.append(.muscles) }
        if body != nil { pages.append(.body) }
        pages.append(.closing)
        return pages
    }
}

/// Une page du bilan de l'année.
public enum YearReviewPage: String, CaseIterable, Sendable, Identifiable {
    case intro
    case volume
    case regularity
    case records
    case muscles
    case body
    case closing

    public var id: String { rawValue }
}

/// Le volume de l'année : seuls les chiffres non nuls s'affichent ; `YearReview.volume` est `nil` quand les trois le sont.
public struct YearVolume: Sendable, Equatable {
    /// Le tonnage des séances de musculation terminées.
    public var tonnageKg: Double
    public var runMeters: Double
    public var rideMeters: Double

    public init(tonnageKg: Double, runMeters: Double, rideMeters: Double) {
        self.tonnageKg = tonnageKg
        self.runMeters = runMeters
        self.rideMeters = rideMeters
    }
}

/// Un jour de la grille de l'année : son niveau d'encre de 0 à 4 (comme la matrice d'assiduité), `nil` hors de la période
/// couverte (avant la première séance, après aujourd'hui, ou hors de l'année).
public struct YearDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var level: Int?
    /// Un jour de l'année encore à venir (l'année n'est pas finie) : la grille le montre à peine, pour que la fin de l'année
    /// reste lisible.
    public var isUpcoming: Bool

    public var id: Date { date }

    public init(date: Date, level: Int?, isUpcoming: Bool = false) {
        self.date = date
        self.level = level
        self.isUpcoming = isUpcoming
    }
}

/// Le mois aux jours entraînés les plus nombreux.
public struct YearMonth: Sendable, Equatable {
    /// Le premier jour du mois, à minuit.
    public var month: Date
    public var trainedDays: Int

    public init(month: Date, trainedDays: Int) {
        self.month = month
        self.trainedDays = trainedDays
    }
}

/// La régularité de l'année : la meilleure suite de semaines réussies, le mois le plus régulier et la grille des semaines.
public struct YearRegularity: Sendable, Equatable {
    /// `nil` sans semaine qui ait atteint l'objectif.
    public var bestStreak: BestStreak?
    /// L'objectif hebdomadaire du moment, auquel les semaines sont jugées.
    public var weeklyTarget: Int
    public var bestMonth: YearMonth?
    /// Une colonne de 7 jours (lundi → dimanche) par semaine, de la semaine du premier jour couvert à celle du 31 décembre.
    public var weeks: [[YearDay]]
    /// Les jours entraînés de l'année.
    public var trainedDays: Int

    public init(bestStreak: BestStreak?, weeklyTarget: Int, bestMonth: YearMonth?, weeks: [[YearDay]], trainedDays: Int) {
        self.bestStreak = bestStreak
        self.weeklyTarget = weeklyTarget
        self.bestMonth = bestMonth
        self.weeks = weeks
        self.trainedDays = trainedDays
    }
}

/// Le progrès d'un exercice sur l'année, en 1RM estimé : du meilleur d'avant son premier record de l'année (celui de l'an
/// d'avant, ou de sa première séance de l'année pour un exercice découvert en cours d'année) au meilleur de l'année.
public struct YearRecordGain: Sendable, Equatable, Identifiable {
    public var exercise: ExerciseReference
    public var name: String
    public var fromKg: Double
    public var toKg: Double

    public var id: ExerciseReference { exercise }
    public var gainKg: Double { toKg - fromKg }

    public init(exercise: ExerciseReference, name: String, fromKg: Double, toKg: Double) {
        self.exercise = exercise
        self.name = name
        self.fromKg = fromKg
        self.toKg = toKg
    }
}

/// Les records de l'année : les records battus (un exercice dans une séance, comme les records récents) et les trois plus
/// grands progrès. `YearReview.records` est `nil` sans record battu.
public struct YearRecords: Sendable, Equatable {
    public var beaten: Int
    /// Trois au plus, du plus grand gain au plus petit ; vide sans record de 1RM estimé (poids du corps seul, par exemple).
    public var gains: [YearRecordGain]

    public init(beaten: Int, gains: [YearRecordGain]) {
        self.beaten = beaten
        self.gains = gains
    }
}

/// Une mesure du corps au premier et au dernier mois qui en ont : la moyenne de chaque mois.
public struct YearBodyChange: Sendable, Equatable {
    public var firstMonth: Date
    public var first: Double
    public var lastMonth: Date
    public var last: Double

    public init(firstMonth: Date, first: Double, lastMonth: Date, last: Double) {
        self.firstMonth = firstMonth
        self.first = first
        self.lastMonth = lastMonth
        self.last = last
    }
}

/// L'âge de forme au début et à la fin de la période, chacun sur sa propre fenêtre de 90 jours.
public struct YearFitnessAgeChange: Sendable, Equatable {
    public var then: FitnessAge
    public var thenDate: Date
    public var now: FitnessAge
    public var nowDate: Date

    public init(then: FitnessAge, thenDate: Date, now: FitnessAge, nowDate: Date) {
        self.then = then
        self.thenDate = thenDate
        self.now = now
        self.nowDate = nowDate
    }
}

/// Le corps : FC repos et VFC (mesurées, hors journées estimées), âge de forme. Chaque ligne manque quand ses deux bouts
/// n'existent pas ; `YearReview.body` est `nil` quand les trois manquent.
public struct YearBody: Sendable, Equatable {
    public var restingHeartRate: YearBodyChange?
    public var hrv: YearBodyChange?
    public var fitnessAge: YearFitnessAgeChange?

    public init(restingHeartRate: YearBodyChange?, hrv: YearBodyChange?, fitnessAge: YearFitnessAgeChange?) {
        self.restingHeartRate = restingHeartRate
        self.hrv = hrv
        self.fitnessAge = fitnessAge
    }
}

/// Ce qu'il faut pour annoncer le bilan (la carte de Stats, la ligne du Profil) : l'année, ses séances, et d'où elle part.
public struct YearReviewSummary: Sendable, Equatable {
    public var year: Int
    public var sessions: Int
    public var start: Date
    public var startsMidYear: Bool
    public var isComplete: Bool

    public init(year: Int, sessions: Int, start: Date, startsMidYear: Bool, isComplete: Bool) {
        self.year = year
        self.sessions = sessions
        self.start = start
        self.startsMidYear = startsMidYear
        self.isComplete = isComplete
    }
}

/// Le calendrier du bilan : quelle année montrer, et quand.
public enum YearReviewCalendar {
    /// Sous ce nombre de séances terminées dans l'année, le bilan ne s'annonce nulle part.
    public static let minimumSessions = 5

    /// L'année de la carte de Stats : l'année en cours en décembre, la précédente en janvier ; `nil` les autres mois (la carte
    /// disparaît, le bilan reste dans le Profil).
    public static func statsYear(now: Date, calendar: Calendar) -> Int? {
        let components = gregorian(calendar).dateComponents([.year, .month], from: now)
        guard let year = components.year, let month = components.month else { return nil }
        switch month {
        case 12: return year
        case 1: return year - 1
        default: return nil
        }
    }

    /// Les années que la ligne du Profil peut montrer, de la préférée à l'autre : celle de Stats en décembre et en janvier ;
    /// le reste de l'année, la dernière année finie, puis l'année en cours à défaut.
    public static func profileYears(now: Date, calendar: Calendar) -> [Int] {
        if let year = statsYear(now: now, calendar: calendar) { return [year] }
        let year = gregorian(calendar).component(.year, from: now)
        return [year - 1, year]
    }

    /// Du 1er janvier à minuit au 1er janvier suivant, dans le fuseau du calendrier (celui de Stats).
    public static func interval(year: Int, calendar: Calendar) -> DateInterval? {
        let gregorian = gregorian(calendar)
        guard let start = gregorian.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = gregorian.date(byAdding: .year, value: 1, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// Les années, mois et semaines du bilan sont grégoriens (#291) : un iPhone en calendrier bouddhiste ou japonais disait
    /// « Ton année 2569 », et un calendrier hégirien ou hébreu découpait ses mois ailleurs. Le fuseau, la langue et le début
    /// de semaine restent ceux du calendrier donné.
    static func gregorian(_ calendar: Calendar) -> Calendar {
        guard calendar.identifier != .gregorian else { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        gregorian.locale = calendar.locale
        gregorian.firstWeekday = calendar.firstWeekday
        gregorian.minimumDaysInFirstWeek = calendar.minimumDaysInFirstWeek
        return gregorian
    }
}
