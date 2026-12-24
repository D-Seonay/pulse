import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The state of a session in progress. It is written as JSON in `ActiveSessionSnapshot.payload` after each change
/// (spec M4 §16); `formatVersion` lets us refuse a format this version cannot read.
public struct LiveSession: Sendable, Equatable, Codable, Identifiable {
    public static let currentFormat = 1

    public var formatVersion: Int
    public var id: UUID
    public var title: String
    public var startedAt: Date
    public var lastActionAt: Date
    public var programID: UUID?
    public var routineDayID: UUID?
    public var appliedAdjustments: [SessionAdjustment]
    public var refusedAdjustments: [SessionAdjustment]
    /// The day's increase rule: it still serves the exercises added during the session, after a relaunch.
    public var policy: ProgressionPolicy
    public var exercises: [LiveExercise]
    public var rest: LiveRest?
    /// The end of a past session entered after the fact (spec M4 §19.4): no rest, no notification, no Live Activity, and the
    /// history read is the one before `startedAt`. `nil` when live; optional, a session saved before M4c is read without it.
    public var pastEndedAt: Date?
    /// The factor of the external loads proposed at launch: 0.9 during a deload week (spec M6 §10). It also applies to the
    /// exercises added or replaced during the session. `nil` means 1; optional, a session saved before is read without it.
    public var loadFactor: Double?
    /// During a deload, its start: the loads of the added or replaced exercises start from the sessions before it, like those
    /// of the launch, so that the 10% drop does not stack. `nil` outside a deload.
    public var deloadStartedAt: Date?

    public init(formatVersion: Int = LiveSession.currentFormat, id: UUID = UUID(), title: String, startedAt: Date,
                lastActionAt: Date, programID: UUID? = nil, routineDayID: UUID? = nil,
                appliedAdjustments: [SessionAdjustment] = [], refusedAdjustments: [SessionAdjustment] = [],
                policy: ProgressionPolicy = ProgressionPolicy(allowsIncrease: true), exercises: [LiveExercise] = [],
                rest: LiveRest? = nil, pastEndedAt: Date? = nil, loadFactor: Double? = nil, deloadStartedAt: Date? = nil) {
        self.formatVersion = formatVersion
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.lastActionAt = lastActionAt
        self.programID = programID
        self.routineDayID = routineDayID
        self.appliedAdjustments = appliedAdjustments
        self.refusedAdjustments = refusedAdjustments
        self.policy = policy
        self.exercises = exercises
        self.rest = rest
        self.pastEndedAt = pastEndedAt
        self.loadFactor = loadFactor
        self.deloadStartedAt = deloadStartedAt
    }

    /// True for a past session entered after the fact.
    public var isPastEntry: Bool { pastEndedAt != nil }

    /// The history the session reads: the one before its start for a past session, the whole history when live.
    public var historyLimit: Date { isPastEntry ? startedAt : .distantFuture }

    /// The history the loads proposed to added or replaced exercises start from: `historyLimit`, brought back to the start of
    /// the deload during a deload.
    public var proposalHistoryLimit: Date { min(historyLimit, deloadStartedAt ?? .distantFuture) }

    /// The factor of the loads proposed to added or replaced exercises: the launch's.
    public var addedLoadFactor: Double { loadFactor ?? 1 }

    /// The exercises already in the session and those a replacement removed from it: changing exercise does not offer them again.
    public var usedExercises: Set<ExerciseReference> {
        Set(exercises.map(\.exercise) + exercises.compactMap(\.replacedExercise))
    }

    /// The planned working sets, warm-up excluded.
    public var plannedWorkingSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.setType != .warmup }.count }
    }

    /// The validated working sets.
    public var doneWorkingSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.setType != .warmup && $0.completedAt != nil }.count }
    }

    /// True as soon as a set is validated, warm-up included: that is what a finished or abandoned session saves. With none,
    /// there is nothing to save (issue #205).
    public var hasValidatedSet: Bool {
        exercises.contains { $0.sets.contains { $0.completedAt != nil } }
    }

    /// The tonnage of the validated sets (spec M4 §8.2).
    public var tonnageKg: Double {
        exercises.reduce(0) { total, exercise in
            let done = exercise.sets.filter { $0.completedAt != nil }.map { set in
                WorkoutSet(order: 0, exercise: exercise.exercise, exerciseName: exercise.name, setType: set.setType,
                           actualWeightKg: set.weightKg, actualReps: set.reps)
            }
            return total + SessionTonnage.kilograms(of: done, loadKind: { _ in exercise.loadKind })
        }
    }

    /// The first unvalidated set, in session order: `nil` when none is left.
    public var nextSet: (exerciseIndex: Int, setIndex: Int)? {
        nextSet(after: nil)
    }

    /// The set validated last, `nil` while none is.
    public var lastCheckedSet: (exerciseIndex: Int, setIndex: Int)? {
        var last: (position: (exerciseIndex: Int, setIndex: Int), completedAt: Date)?
        for position in orderedSets {
            guard let completedAt = exercises[position.exerciseIndex].sets[position.setIndex].completedAt else { continue }
            if completedAt >= last?.completedAt ?? .distantPast { last = (position, completedAt) }
        }
        return last?.position
    }

    /// The first unvalidated set after `position` in session order, starting over from the beginning after the last
    /// (spec M4 §15.2); without `position`, the first unvalidated one.
    public func nextSet(after position: (exerciseIndex: Int, setIndex: Int)?) -> (exerciseIndex: Int, setIndex: Int)? {
        let order = orderedSets
        let start = position.flatMap { position in order.firstIndex { $0 == position } }.map { $0 + 1 } ?? 0
        return (order[start...] + order[..<start]).first { exercises[$0.exerciseIndex].sets[$0.setIndex].completedAt == nil }
    }

    /// All sets in session order. A single exercise keeps its sets in their order. The exercises of the same superset do their
    /// warm-ups first, exercise by exercise, then alternate their working sets: A1, B1, A2, B2… A round pairs the sets of the
    /// same rank among the working sets, not of the same raw rank (issue #203). A replacement that came in midway resumes at
    /// the round of the replaced exercise (`roundOffset`); its warm-ups go right before its first working set, not before the
    /// rounds already done.
    private var orderedSets: [(exerciseIndex: Int, setIndex: Int)] {
        var order: [(exerciseIndex: Int, setIndex: Int)] = []
        var start = 0
        while start < exercises.count {
            let block = block(containing: start)
            if block.count == 1 {
                order += exercises[start].sets.indices.map { (start, $0) }
            } else {
                order += orderedSets(ofSuperset: block)
            }
            start = block.upperBound
        }
        return order
    }

    private func orderedSets(ofSuperset block: Range<Int>) -> [(exerciseIndex: Int, setIndex: Int)] {
        var order: [(exerciseIndex: Int, setIndex: Int)] = []
        let lanes = block.map { index in
            (index: index, offset: roundOffset(of: index), warmups: exercises[index].sets.indices.filter { !isWorking($0, of: index) },
             working: exercises[index].sets.indices.filter { isWorking($0, of: index) })
        }
        for lane in lanes where lane.offset == 0 || lane.working.isEmpty {
            order += lane.warmups.map { (lane.index, $0) }
        }
        for round in 0..<(lanes.map { $0.offset + $0.working.count }.max() ?? 0) {
            for lane in lanes where lane.working.indices.contains(round - lane.offset) {
                if round == lane.offset, lane.offset > 0 { order += lane.warmups.map { (lane.index, $0) } }
                order.append((lane.index, lane.working[round - lane.offset]))
            }
        }
        return order
    }

    /// The superset rounds already done before the exercise's first working set: 0, except for a replacement. Bounded on both
    /// sides: a negative or huge value, read from a damaged JSON, neither breaks nor slows the order of the sets.
    private func roundOffset(of exerciseIndex: Int) -> Int {
        min(max(0, exercises[exerciseIndex].roundOffset ?? 0), Self.maxRoundOffset)
    }

    /// No superset has that many rounds.
    static let maxRoundOffset = 100

    private func isWorking(_ setIndex: Int, of exerciseIndex: Int) -> Bool {
        exercises[exerciseIndex].sets[setIndex].setType != .warmup
    }

    /// The single exercise, or the neighboring exercises of the same superset.
    func block(containing index: Int) -> Range<Int> {
        guard let group = exercises[index].supersetGroup else { return index..<(index + 1) }
        var start = index
        while start > 0, exercises[start - 1].supersetGroup == group { start -= 1 }
        var end = index + 1
        while end < exercises.count, exercises[end].supersetGroup == group { end += 1 }
        return start..<end
    }

    /// The round of a set in its superset: its rank among the exercise's working sets. `nil` for a warm-up, which comes before
    /// the first round.
    func round(ofSet setIndex: Int, in exerciseIndex: Int) -> Int? {
        guard isWorking(setIndex, of: exerciseIndex) else { return nil }
        return roundOffset(of: exerciseIndex) + exercises[exerciseIndex].sets[..<setIndex].count(where: { $0.setType != .warmup })
    }

    /// True when the working set of round `round` is still to do on the exercise; false if it does not have that many sets.
    func isRoundPending(_ round: Int, in exerciseIndex: Int) -> Bool {
        let working = exercises[exerciseIndex].sets.filter { $0.setType != .warmup }
        let rank = round - roundOffset(of: exerciseIndex)
        return working.indices.contains(rank) && working[rank].completedAt == nil
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Returns `nil` for an unknown format or an unreadable JSON: the caller then offers to abandon the session.
    public static func decode(_ data: Data) -> LiveSession? {
        struct Header: Decodable { var formatVersion: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.formatVersion == currentFormat else {
            return nil
        }
        return try? JSONDecoder().decode(LiveSession.self, from: data)
    }
}

public struct LiveExercise: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var exercise: ExerciseReference
    public var name: String
    public var loadKind: LoadKind
    public var tracksDuration: Bool
    public var isBarbell: Bool
    public var incrementKg: Double
    public var supersetGroup: Int?
    /// The routine's rest, with the day's extra.
    public var restSeconds: Int
    public var rpeCap: Double?
    /// What the day changed, or the reason for the increase (spec M4 §14.3).
    public var dayNote: String?
    /// « Dernière fois 70 × 5 · 5 ».
    public var lastTimeText: String?
    /// The same thing said to VoiceOver: « Dernière fois : 70 kilos, 5 répétitions, puis 5 répétitions ». Optional: a session
    /// saved before M8 is read without it.
    public var lastTimeSpoken: String?
    /// How many sets `lastTimeText` sums up. Optional: a session saved before decodes without it and keeps its line.
    public var lastTimeSetCount: Int?
    public var note: String?
    public var sets: [LiveSet]
    /// The exercise's automatic warm-up, to recompute it when the first working load changes; `nil` when Pulse does not warm it
    /// up. Optional: a session saved before M4c is read without it.
    public var warmupPlan: LiveWarmupPlan?
    /// The exercise this one replaces from the « Remplacer » menu, and why (spec M4 §19.3). Optional, like `warmupPlan`.
    public var replacedExercise: ExerciseReference?
    public var replacementReason: ReplacementReason?
    /// The day's load drop (return after a break, repeated failures), as long as it is not restored. Optional: a session saved
    /// before is read without it.
    public var loadDrop: LiveLoadDrop?
    /// The exercise's bar, saved or guessed, if it is loaded with plates (issue #153). Optional, like `loadDrop`.
    public var barType: BarType?
    /// False when the exercise does not ask for the RPE (issue #153); `nil` asks for it, like a session saved before.
    public var rpeEnabled: Bool?
    /// The long-term goal of the detail screen (issue #150), frozen at launch if not yet reached: the set that reaches it
    /// carries its mark. Optional: a session saved before is read without it.
    public var longTermGoal: LongTermGoal?
    /// For a replacement that entered a superset in progress: the rounds the replaced exercise had already done. Its first
    /// working set is the one of the next round, not the first. `nil` means 0; optional, like `loadDrop`.
    public var roundOffset: Int?
    /// False for a cardio machine: the set has no load column. `nil` shows it, like a session saved before.
    public var tracksLoad: Bool?

    /// True when the set row shows the RPE field.
    public var asksRPE: Bool {
        rpeEnabled ?? true
    }

    /// True when the set row shows the load field.
    public var showsLoad: Bool {
        tracksLoad ?? true
    }

    /// True when the « Précédent » column already shows every set of last time, so the « Dernière fois » line would add
    /// nothing. False without the count, or as soon as last time had more sets than the column shows (a set deleted during
    /// the session, a shorter session today).
    public var previousColumnShowsLastTime: Bool {
        guard let count = lastTimeSetCount, count > 0 else { return false }
        return sets.filter { $0.previous != nil }.count >= count
    }

    public init(id: UUID = UUID(), exercise: ExerciseReference, name: String, loadKind: LoadKind, tracksDuration: Bool,
                isBarbell: Bool, incrementKg: Double, supersetGroup: Int? = nil, restSeconds: Int, rpeCap: Double? = nil,
                dayNote: String? = nil, lastTimeText: String? = nil, lastTimeSpoken: String? = nil,
                lastTimeSetCount: Int? = nil, note: String? = nil, sets: [LiveSet],
                warmupPlan: LiveWarmupPlan? = nil, replacedExercise: ExerciseReference? = nil,
                replacementReason: ReplacementReason? = nil, loadDrop: LiveLoadDrop? = nil, barType: BarType? = nil,
                rpeEnabled: Bool? = nil, longTermGoal: LongTermGoal? = nil, tracksLoad: Bool? = nil) {
        self.id = id
        self.exercise = exercise
        self.name = name
        self.loadKind = loadKind
        self.tracksDuration = tracksDuration
        self.isBarbell = isBarbell
        self.incrementKg = incrementKg
        self.supersetGroup = supersetGroup
        self.restSeconds = restSeconds
        self.rpeCap = rpeCap
        self.dayNote = dayNote
        self.lastTimeText = lastTimeText
        self.lastTimeSpoken = lastTimeSpoken
        self.lastTimeSetCount = lastTimeSetCount
        self.note = note
        self.sets = sets
        self.warmupPlan = warmupPlan
        self.replacedExercise = replacedExercise
        self.replacementReason = replacementReason
        self.loadDrop = loadDrop
        self.barType = barType
        self.rpeEnabled = rpeEnabled
        self.longTermGoal = longTermGoal
        self.tracksLoad = tracksLoad
    }
}

/// How an exercise's warm-up is computed (spec M4 §8.3): the rounding of its loads and the maximum number of sets.
public struct LiveWarmupPlan: Sendable, Equatable, Codable {
    public var rounding: WeightRounding
    /// `warmupSetCount` of the exercise's settings; `nil` keeps all sets.
    public var maxCount: Int?

    public init(rounding: WeightRounding, maxCount: Int?) {
        self.rounding = rounding
        self.maxCount = maxCount
    }
}

/// A set in a session. As long as `isEdited` is false, `weightKg`, `reps` and `durationSeconds` equal the proposal.
public struct LiveSet: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var setType: SetType
    /// The same set the last time: « 70 × 5 ».
    public var previous: String?
    /// The same thing said to VoiceOver: « 70 kilos, 5 répétitions ». Optional: a session saved before M8 is read without it.
    public var previousSpoken: String?
    public var proposed: ProposedSet
    /// The day's goal, frozen at the start of the session (Overload, `SPEC.md` §7.10): Pulse's proposal for a working set of
    /// an exercise already done. `nil` the first time on the exercise, for a set added during the session and for a warm-up.
    /// It follows neither the proposal that changes during the session (carried load, prefilled next set) nor the set's type.
    /// Optional: a session in progress saved before is read without a goal.
    public var goal: ProposedSet?
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?
    /// The distance of a cardio set, in meters, always typed by hand: Pulse does not propose it. Optional: a session saved
    /// before is read without it.
    public var distanceMeters: Double?
    public var rpe: Double?
    /// True when a value was changed by hand.
    public var isEdited: Bool
    public var completedAt: Date?

    public init(id: UUID = UUID(), setType: SetType = .working, previous: String? = nil, previousSpoken: String? = nil,
                proposed: ProposedSet, weightKg: Double? = nil, reps: Int? = nil, durationSeconds: Int? = nil,
                rpe: Double? = nil, isEdited: Bool = false, completedAt: Date? = nil, goal: ProposedSet? = nil,
                distanceMeters: Double? = nil) {
        self.id = id
        self.setType = setType
        self.previous = previous
        self.previousSpoken = previousSpoken
        self.proposed = proposed
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.isEdited = isEdited
        self.completedAt = completedAt
        self.goal = goal
    }

    /// A set that takes the values of its proposal.
    public init(proposed: ProposedSet, previous: String?, previousSpoken: String? = nil) {
        self.init(previous: previous, previousSpoken: previousSpoken, proposed: proposed, weightKg: proposed.weightKg,
                  reps: proposed.reps, durationSeconds: proposed.durationSeconds)
    }
}

/// The rest timer in progress.
public struct LiveRest: Sendable, Equatable, Codable {
    public var startedAt: Date
    public var endsAt: Date
    public var exerciseID: UUID

    public init(startedAt: Date, endsAt: Date, exerciseID: UUID) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.exerciseID = exerciseID
    }
}
