import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// The sessions done against those planned for one discipline of the week.
public struct WeekReviewTally: Sendable, Equatable {
    public var done: Int
    public var planned: Int

    public init(done: Int, planned: Int) {
        self.done = done
        self.planned = planned
    }

    /// Neither done nor planned: the discipline is not shown.
    public var isEmpty: Bool { done == 0 && planned == 0 }
}

/// A muscle group and its weighted sets of the week (1 per working set on a primary muscle, 0.5 on a secondary, like the
/// Muscles view).
public struct WeekReviewGroup: Sendable, Equatable, Identifiable {
    public var group: MuscleGroup
    public var sets: Double

    public var id: MuscleGroup { group }

    public init(group: MuscleGroup, sets: Double) {
        self.group = group
        self.sets = sets
    }
}

/// A planned session of the following week, from the dated Planning week.
public struct WeekReviewPlannedDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var name: String
    public var kind: RoutineDayKind

    public var id: Date { date }

    public init(date: Date, name: String, kind: RoutineDayKind) {
        self.date = date
        self.name = name
        self.kind = kind
    }
}

/// The deload of the following week: accepted (it still runs on Monday), or offered on Today right now.
public enum WeekReviewDeload: Sendable, Equatable {
    case planned(until: Date)
    case proposed
}

/// The preview of the following week: its planned sessions and its deload, if any.
public struct WeekReviewNextWeek: Sendable, Equatable {
    /// The Monday of the following week, at midnight.
    public var weekStart: Date
    public var days: [WeekReviewPlannedDay]
    public var deload: WeekReviewDeload?

    public init(weekStart: Date, days: [WeekReviewPlannedDay], deload: WeekReviewDeload?) {
        self.weekStart = weekStart
        self.days = days
        self.deload = deload
    }
}

/// The tone of the recap: an empty or almost empty week (holidays, illness) is told gently, never as a failure.
public enum WeekReviewTone: Sendable, Equatable {
    /// No session, or only one when at least three were planned.
    case quiet
    /// Some sessions done, not all the planned ones (or no program).
    case steady
    /// All the planned sessions are done.
    case complete
}

/// The recap of a week from Monday to Sunday, the Planning week (`WeekSchedule.weekStart`). Computed on the fly, never
/// stored: its figures come from the same functions as the Stats views, on that week alone.
public struct WeekReview: Sendable, Equatable, Identifiable {
    /// The Monday of the week, at midnight.
    public var weekStart: Date
    /// True while the week is not over (the recap read on a Sunday before midnight).
    public var isInProgress: Bool
    public var strength: WeekReviewTally
    public var run: WeekReviewTally
    /// The non-warm-up sets of the finished strength sessions (Sessions view).
    public var workingSets: Int
    /// The tonnage of the counted strength sessions (Load view).
    public var tonnageKg: Double
    /// The three most trained muscle groups, from the most to the least trained.
    public var topGroups: [WeekReviewGroup]
    /// The weighted sets per muscle (Muscles view), for the muscle map of the shared image.
    public var muscleWeights: [Muscle: Double]
    /// The meters run (Load view).
    public var runMeters: Double
    /// The average sleep per measured night, in minutes (Biometrics view); `nil` with no measured night.
    public var sleepMinutes: Double?
    public var sleepGoalMinutes: Int
    /// The average score of the week, and that of the week before (Biometrics view); `nil` with no score.
    public var score: StatsComparison?
    /// The strength records broken in the week, from the most recent to the oldest, at most `RecentRecords.maximumLines`.
    public var records: [RecentRecordLine]
    /// The number of exercises that broke a record in a session of the week (no cap).
    public var recordCount: Int
    /// The best run times set in the week (5 km, 10 km, half marathon).
    public var runRecords: [RunBest]
    /// `nil` when the following week is already past (an old recap).
    public var nextWeek: WeekReviewNextWeek?

    public var id: Date { weekStart }

    public init(weekStart: Date, isInProgress: Bool, strength: WeekReviewTally, run: WeekReviewTally, workingSets: Int,
                tonnageKg: Double, topGroups: [WeekReviewGroup], muscleWeights: [Muscle: Double], runMeters: Double,
                sleepMinutes: Double?, sleepGoalMinutes: Int, score: StatsComparison?, records: [RecentRecordLine],
                recordCount: Int, runRecords: [RunBest], nextWeek: WeekReviewNextWeek?) {
        self.weekStart = weekStart
        self.isInProgress = isInProgress
        self.strength = strength
        self.run = run
        self.workingSets = workingSets
        self.tonnageKg = tonnageKg
        self.topGroups = topGroups
        self.muscleWeights = muscleWeights
        self.runMeters = runMeters
        self.sleepMinutes = sleepMinutes
        self.sleepGoalMinutes = sleepGoalMinutes
        self.score = score
        self.records = records
        self.recordCount = recordCount
        self.runRecords = runRecords
        self.nextWeek = nextWeek
    }

    public var sessionsDone: Int { strength.done + run.done }
    public var sessionsPlanned: Int { strength.planned + run.planned }
    /// The strength and run records of the week.
    public var totalRecords: Int { recordCount + runRecords.count }

    public var tone: WeekReviewTone {
        Self.tone(done: sessionsDone, planned: sessionsPlanned)
    }

    /// Quiet with no session, or with only one when at least three were planned; complete when everything planned is done;
    /// steady otherwise.
    public static func tone(done: Int, planned: Int) -> WeekReviewTone {
        if done == 0 || (done == 1 && planned >= 3) { return .quiet }
        if planned > 0 && done >= planned { return .complete }
        return .steady
    }

    /// The gap between the average score and the week before, in points; `nil` without one of the two averages.
    public var scoreChange: Double? {
        guard let score, let previous = score.previous else { return nil }
        return score.value - previous
    }
}

/// What the recap reads: the profile and the program, the sessions (the whole history, for the records and the deload), the
/// scores since the week before, the dated week's rows for the week and the next one, the exercises and the best run
/// segments.
public struct WeekReviewInput: Sendable {
    public var profile: UserProfile?
    public var program: Program?
    public var sessions: [WorkoutSession]
    public var recoveries: [DailyRecovery]
    public var overrides: [ScheduledDay]
    public var directory: ExerciseDirectory
    public var runEfforts: [UUID: RunBestEfforts]
    /// The load of the other Apple Health workouts, for the offered deload (like Today).
    public var extraLoad: [LoadSession]

    public init(profile: UserProfile?, program: Program?, sessions: [WorkoutSession], recoveries: [DailyRecovery],
                overrides: [ScheduledDay] = [], directory: ExerciseDirectory, runEfforts: [UUID: RunBestEfforts] = [:],
                extraLoad: [LoadSession] = []) {
        self.profile = profile
        self.program = program
        self.sessions = sessions
        self.recoveries = recoveries
        self.overrides = overrides
        self.directory = directory
        self.runEfforts = runEfforts
        self.extraLoad = extraLoad
    }
}
