import Foundation

/// The limits of a shared program link (design of 2026-12-26, §5.3). The site holds the same values in `SHARE_LIMITS`.
public enum SharedProgramLimits {
    /// The whole address the app shares, in characters: the app refuses to share a larger program.
    public static let addressLength = 8_000
    /// What follows `#` in the address, `v1.` included, in characters: what a reader measures, since the address it was
    /// opened with changes with the page, its language and what an app adds before the `#`.
    public static let fragmentLength = 8_000
    /// The JSON once inflated, in bytes.
    public static let jsonBytes = 100_000
    public static let days = 20
    public static let exercisesPerDay = 30
    public static let customExercises = 40
    /// The ranges per set of one exercise.
    public static let setTargets = 10
    /// A name (program, day, custom exercise) is cut there, in Unicode scalars.
    public static let nameLength = 80
}

/// What a shared program link carries (§5.2), as it is written: the shape and the limits are checked, the numbers are
/// not. Nothing here knows the catalog: turning this into a program the app can save is the job of the services.
public struct SharedProgram: Sendable, Equatable {
    /// Cleaned (see `SharedProgramLink.cleanName`); empty when the link gives none.
    public var name: String
    /// Monday to Sunday: an index into `days`, or nil for a rest day.
    public var week: [Int?]
    public var days: [SharedProgramDay]
    /// The custom exercises the rows point to. Nil stands for an entry this version cannot represent: no name, a category it
    /// does not know. It keeps its place so the rows after it still point to the right exercise.
    public var customExercises: [SharedCustomExercise?]

    public init(name: String, week: [Int?], days: [SharedProgramDay], customExercises: [SharedCustomExercise?] = []) {
        self.name = name
        self.week = week
        self.days = days
        self.customExercises = customExercises
    }

    /// The training days of the week.
    public var sessionsPerWeek: Int {
        week.count { $0 != nil }
    }

    /// The rows of every strength day, the ones this version cannot represent included.
    public var exerciseCount: Int {
        days.reduce(0) { total, day in
            if case .strength(let exercises) = day.content { total + exercises.count } else { total }
        }
    }
}

public struct SharedProgramDay: Sendable, Equatable {
    public enum Content: Sendable, Equatable {
        case strength([SharedProgramExercise])
        case run(SharedProgramRun)
    }

    /// Cleaned; empty when the link gives none.
    public var name: String
    public var content: Content

    public init(name: String, content: Content) {
        self.name = name
        self.content = content
    }
}

/// A row of a strength day. For an exercise counted in time, the reps are seconds, as in `RoutineExercise`.
public struct SharedProgramExercise: Sendable, Equatable {
    public enum Reference: Sendable, Equatable {
        /// An exercise identifier of the catalog, which this version may not know.
        case catalog(String)
        /// An index into `SharedProgram.customExercises`, which may point outside of it.
        case custom(Int)
    }

    public var reference: Reference
    public var sets: Int
    public var repsMin: Int
    public var repsMax: Int
    public var targetRPE: Double
    public var restSeconds: Int
    public var supersetGroup: Int?
    /// One range per set when the link gives them: as written, so there may be more or fewer than `sets`.
    public var setTargets: [SetTarget]?

    public init(reference: Reference, sets: Int, repsMin: Int, repsMax: Int, targetRPE: Double, restSeconds: Int,
                supersetGroup: Int? = nil, setTargets: [SetTarget]? = nil) {
        self.reference = reference
        self.sets = sets
        self.repsMin = repsMin
        self.repsMax = repsMax
        self.targetRPE = targetRPE
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.setTargets = setTargets
    }
}

public struct SharedProgramRun: Sendable, Equatable {
    /// A `RunType` raw value today; kept as written, since a later version may add one. Empty when the link gives none.
    public var type: String
    public var minutes: Int?
    public var kilometers: Double?
    /// As written, outside `IntervalWorkout`'s ranges included.
    public var intervals: IntervalWorkout?

    public init(type: String, minutes: Int? = nil, kilometers: Double? = nil, intervals: IntervalWorkout? = nil) {
        self.type = type
        self.minutes = minutes
        self.kilometers = kilometers
        self.intervals = intervals
    }
}

/// A custom exercise of the sender, with the fields of `UserExercise` that travel.
public struct SharedCustomExercise: Sendable, Equatable {
    /// Cleaned, never empty.
    public var name: String
    public var primaryMuscle: Muscle
    /// In the order of `Muscle.allCases`, once each, without the primary muscle.
    public var secondaryMuscles: [Muscle]
    public var equipment: Equipment
    public var pattern: MovementPattern
    public var region: BodyRegion
    public var loadKind: LoadKind
    public var isUnilateral: Bool
    public var isCompound: Bool
    public var tracksDuration: Bool
    /// As written; nil when the link gives none.
    public var incrementKg: Double?
    /// As written; nil when the link gives none.
    public var restSeconds: Int?

    public init(name: String, primaryMuscle: Muscle, secondaryMuscles: [Muscle] = [], equipment: Equipment, pattern: MovementPattern,
                region: BodyRegion, loadKind: LoadKind = .external, isUnilateral: Bool = false, isCompound: Bool = false,
                tracksDuration: Bool = false, incrementKg: Double? = nil, restSeconds: Int? = nil) {
        self.name = name
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.pattern = pattern
        self.region = region
        self.loadKind = loadKind
        self.isUnilateral = isUnilateral
        self.isCompound = isCompound
        self.tracksDuration = tracksDuration
        self.incrementKg = incrementKg
        self.restSeconds = restSeconds
    }
}

/// What reading a link ends in. There is no fourth outcome: reading never throws.
public enum SharedProgramReading: Sendable, Equatable {
    case program(SharedProgram)
    /// A link written by a later version of the format.
    case newer
    /// Anything else: no link, a link cut short, a wrong type, a limit exceeded.
    case unreadable
}
