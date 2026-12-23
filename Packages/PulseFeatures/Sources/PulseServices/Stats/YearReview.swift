import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// « Ton année avec Pulse »: the recap of a calendar year, page by page. Everything is computed on demand from the
/// sessions, the scores and the VO2 max Pulse already read; nothing is stored. Each part is `nil` (or empty) when its data
/// is missing: the matching page is not shown, never a « pas assez de données » in the recap.
public struct YearReview: Sendable, Equatable {
    /// The calendar year.
    public var year: Int
    /// The first covered day, at midnight: January 1, or the day of the first session when it falls in the year.
    public var start: Date
    /// The last covered day, at midnight: December 31, or today while the year is not over.
    public var end: Date
    /// True when the first session falls after January 1: the recap says « Depuis le 24 novembre », not « toute l'année ».
    public var startsMidYear: Bool
    /// True once the year is over.
    public var isComplete: Bool
    /// The finished sessions of the year: strength, run and bike.
    public var sessions: Int
    /// Their total duration, in minutes.
    public var minutes: Double
    public var volume: YearVolume?
    public var regularity: YearRegularity
    public var records: YearRecords?
    /// The three most trained muscles, in weighted sets like the Muscles view; empty without strength training.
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

    /// The pages to flip through, in order: the introduction and the last page always, the others when they have something to say.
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

/// A page of the year recap.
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

/// The year's volume: only the non-zero figures are shown; `YearReview.volume` is `nil` when all three are.
public struct YearVolume: Sendable, Equatable {
    /// The tonnage of the finished strength sessions.
    public var tonnageKg: Double
    public var runMeters: Double
    public var rideMeters: Double

    public init(tonnageKg: Double, runMeters: Double, rideMeters: Double) {
        self.tonnageKg = tonnageKg
        self.runMeters = runMeters
        self.rideMeters = rideMeters
    }
}

/// A day of the year grid: its ink level from 0 to 4 (like the consistency matrix), `nil` outside the covered period
/// (before the first session, after today, or outside the year).
public struct YearDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var level: Int?
    /// A day of the year still to come (the year is not over): the grid barely shows it, so the end of the year stays
    /// readable.
    public var isUpcoming: Bool

    public var id: Date { date }

    public init(date: Date, level: Int?, isUpcoming: Bool = false) {
        self.date = date
        self.level = level
        self.isUpcoming = isUpcoming
    }
}

/// The month with the most trained days.
public struct YearMonth: Sendable, Equatable {
    /// The first day of the month, at midnight.
    public var month: Date
    public var trainedDays: Int

    public init(month: Date, trainedDays: Int) {
        self.month = month
        self.trainedDays = trainedDays
    }
}

/// The year's consistency: the best run of met weeks, the most consistent month and the week grid.
public struct YearRegularity: Sendable, Equatable {
    /// `nil` without a week that reached the target.
    public var bestStreak: BestStreak?
    /// The current weekly target, against which the weeks are judged.
    public var weeklyTarget: Int
    public var bestMonth: YearMonth?
    /// One column of 7 days (Monday → Sunday) per week, from the week of the first covered day to that of December 31.
    public var weeks: [[YearDay]]
    /// The trained days of the year.
    public var trainedDays: Int

    public init(bestStreak: BestStreak?, weeklyTarget: Int, bestMonth: YearMonth?, weeks: [[YearDay]], trainedDays: Int) {
        self.bestStreak = bestStreak
        self.weeklyTarget = weeklyTarget
        self.bestMonth = bestMonth
        self.weeks = weeks
        self.trainedDays = trainedDays
    }
}

/// An exercise's gain over the year, in estimated 1RM: from the best before its first record of the year (that of the year
/// before, or of its first session of the year for an exercise discovered during the year) to the best of the year.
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

/// The year's records: the broken records (one exercise in one session, like the recent records) and the three biggest
/// gains. `YearReview.records` is `nil` without a broken record.
public struct YearRecords: Sendable, Equatable {
    public var beaten: Int
    /// At most three, from the biggest gain to the smallest; empty without an estimated 1RM record (bodyweight only, for example).
    public var gains: [YearRecordGain]

    public init(beaten: Int, gains: [YearRecordGain]) {
        self.beaten = beaten
        self.gains = gains
    }
}

/// A body measure in the first and the last month that have one: the average of each month.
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

/// The fitness age at the start and at the end of the period, each on its own 90-day window.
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

/// The body: resting heart rate and HRV (measured, excluding estimated days), fitness age. Each row is missing when its two
/// ends do not exist; `YearReview.body` is `nil` when all three are missing.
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

/// What is needed to announce the recap (the Stats card, the Profile row): the year, its sessions, and where it starts.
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

/// The recap calendar: which year to show, and when.
public enum YearReviewCalendar {
    /// Under this number of finished sessions in the year, the recap is announced nowhere.
    public static let minimumSessions = 5

    /// The year of the Stats card: the current year in December, the previous one in January; `nil` in other months (the card
    /// disappears, the recap stays in the Profile).
    public static func statsYear(now: Date, calendar: Calendar) -> Int? {
        let components = gregorian(calendar).dateComponents([.year, .month], from: now)
        guard let year = components.year, let month = components.month else { return nil }
        switch month {
        case 12: return year
        case 1: return year - 1
        default: return nil
        }
    }

    /// The years the Profile row can show, from the preferred to the other: the Stats one in December and January; the rest of
    /// the year, the last finished year, then the current year by default.
    public static func profileYears(now: Date, calendar: Calendar) -> [Int] {
        if let year = statsYear(now: now, calendar: calendar) { return [year] }
        let year = gregorian(calendar).component(.year, from: now)
        return [year - 1, year]
    }

    /// From January 1 at midnight to the following January 1, in the calendar's time zone (the Stats one).
    public static func interval(year: Int, calendar: Calendar) -> DateInterval? {
        let gregorian = gregorian(calendar)
        guard let start = gregorian.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = gregorian.date(byAdding: .year, value: 1, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// The recap's years, months and weeks are Gregorian (#291): an iPhone on a Buddhist or Japanese calendar said
    /// « Ton année 2569 », and a Hijri or Hebrew calendar cut its months elsewhere. The time zone, the language and the start
    /// of the week stay those of the given calendar.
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
