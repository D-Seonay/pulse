import Foundation

/// An exercise of a routine day, with its parameters (spec M2 §5.3).
public struct RoutineExercise: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var order: Int
    public var exercise: ExerciseReference
    public var sets: Int
    public var repsMin: Int
    public var repsMax: Int
    public var targetRPE: Double
    public var restSeconds: Int
    public var supersetGroup: Int?
    /// Range per set, when it differs from `repsMin...repsMax`; the index is the set's, starting at 0.
    public var setTargets: [SetTarget]?

    public init(id: UUID = UUID(), order: Int, exercise: ExerciseReference, sets: Int, repsMin: Int, repsMax: Int,
                targetRPE: Double, restSeconds: Int, supersetGroup: Int? = nil, setTargets: [SetTarget]? = nil) {
        self.id = id
        self.order = order
        self.exercise = exercise
        self.sets = sets
        self.repsMin = repsMin
        self.repsMax = repsMax
        self.targetRPE = targetRPE
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.setTargets = setTargets
    }

    /// Rep range of set `index` (starting at 0): its own target if it has one, otherwise `repsMin...repsMax`.
    /// A range entered backwards is returned in order: it never crashes.
    public func repRange(forSet index: Int) -> ClosedRange<Int> {
        if let setTargets, setTargets.indices.contains(index) {
            let target = setTargets[index]
            return min(target.repsMin, target.repsMax)...max(target.repsMin, target.repsMax)
        }
        return min(repsMin, repsMax)...max(repsMin, repsMax)
    }
}

/// A day of a program: strength (exercises) or run (type and target).
public struct RoutineDay: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var order: Int
    public var name: String
    public var kind: RoutineDayKind
    public var runType: RunType?
    public var runTargetMinutes: Int?
    public var runTargetKm: Double?
    /// The guided intervals of a run of type `.intervals`; `nil` for a free run, guided by its target alone.
    public var runIntervals: IntervalWorkout?
    public var exercises: [RoutineExercise]
    /// The mixed circuit of a Hyrox-style day; `nil` for a plain strength or run day.
    public var mixedCircuit: MixedCircuit?

    public var isMixed: Bool { mixedCircuit != nil }

    public init(id: UUID = UUID(), order: Int, name: String, kind: RoutineDayKind, runType: RunType? = nil,
                runTargetMinutes: Int? = nil, runTargetKm: Double? = nil, runIntervals: IntervalWorkout? = nil,
                exercises: [RoutineExercise] = [], mixedCircuit: MixedCircuit? = nil) {
        self.id = id
        self.order = order
        self.name = name
        self.kind = kind
        self.runType = runType
        self.runTargetMinutes = runTargetMinutes
        self.runTargetKm = runTargetKm
        self.runIntervals = runIntervals
        self.exercises = exercises
        self.mixedCircuit = mixedCircuit
    }
}

/// The user's program: a copy of a template or a free creation. `weekLayout`: 7 entries, Monday to Sunday.
public struct Program: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    public var templateID: String?
    public var sessionsPerWeek: Int
    public var weekLayout: [UUID?]
    public var isArchived: Bool
    public var days: [RoutineDay]
    /// The block of 4 to 8 weeks that organizes the program (#247); `nil`: progression moves session by session, no block.
    public var block: TrainingBlock?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, templateID: String? = nil, sessionsPerWeek: Int, weekLayout: [UUID?],
                isArchived: Bool = false, days: [RoutineDay], block: TrainingBlock? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.name = name
        self.templateID = templateID
        self.sessionsPerWeek = sessionsPerWeek
        self.weekLayout = weekLayout
        self.isArchived = isArchived
        self.days = days
        self.block = block
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Copies a bundled template into an editable program (spec M2 §4.3), without a block: bundled templates are exempt (#247).
    public init(template: ProgramTemplate, now: Date) {
        let days = template.days.enumerated().map { index, day in
            RoutineDay(order: index, name: day.name.localized, kind: day.kind, runType: day.run?.type,
                       runTargetMinutes: day.run?.targetMinutes, runTargetKm: day.run?.targetKm,
                       exercises: day.exercises.enumerated().map { position, exercise in
                           RoutineExercise(order: position, exercise: .content(id: exercise.exercise), sets: exercise.sets,
                                           repsMin: exercise.repsMin, repsMax: exercise.repsMax, targetRPE: exercise.targetRPE,
                                           restSeconds: exercise.restSeconds, supersetGroup: exercise.supersetGroup)
                       }, mixedCircuit: day.mixedCircuit)
        }
        let idsByTemplateDay = Dictionary(zip(template.days.map(\.id), days.map(\.id)), uniquingKeysWith: { first, _ in first })
        self.init(name: template.name.localized, templateID: template.id, sessionsPerWeek: template.sessionsPerWeek,
                  weekLayout: template.suggestedWeek.map { $0.flatMap { idsByTemplateDay[$0] } },
                  days: days, createdAt: now, updatedAt: now)
    }
}
