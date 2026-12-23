import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// A record beaten during the session, with its kind: « Développé couché à la barre : 72,5 kg, nouveau record de charge ».
public struct BeatenRecord: Sendable, Equatable {
    public var exerciseName: String
    public var kind: RecordKind
    public var text: String
    /// The same text spoken in words for VoiceOver: « kilos » for « kg », « maximum estimé sur une répétition » for « 1RM estimé ».
    public var spokenText: String

    public init(exerciseName: String, kind: RecordKind, text: String, spokenText: String? = nil) {
        self.exerciseName = exerciseName
        self.kind = kind
        self.text = text
        self.spokenText = spokenText ?? text
    }

    /// The text without the ending « , nouveau record… »: « Développé couché à la barre : 72,5 kg », for a line already marked
    /// with a trophy (the share card).
    public var headline: String {
        guard let range = text.range(of: String(localized: ", nouveau record", bundle: .module), options: .backwards) else {
            return text
        }
        return String(text[..<range.lowerBound])
    }
}

/// A long-term goal reached for the first time during the session (issue #150): « Objectif à long terme atteint :
/// Développé couché à la barre, 100 kg × 5 ».
public struct ReachedLongTermGoal: Sendable, Equatable {
    public var exerciseName: String
    public var goal: LongTermGoal

    public init(exerciseName: String, goal: LongTermGoal) {
        self.exerciseName = exerciseName
        self.goal = goal
    }

    public var text: String {
        let weight = "\(LiveSessionText.weight(goal.weightKg)) \(PulseUnits.current.weightSymbol)"
        return String(localized: "Objectif à long terme atteint : \(exerciseName), \(weight) × \(goal.reps)", bundle: .module)
    }

    /// The same text spoken in words: « …, 100 kilos, 5 répétitions ».
    public var spokenText: String {
        let values = "\(LiveSessionText.kilosSpoken(goal.weightKg)), \(LiveSessionText.repetitions(goal.reps))"
        return String(localized: "Objectif à long terme atteint : \(exerciseName), \(values)", bundle: .module)
    }
}

/// The end-of-session recap (spec M4 §17): duration, tonnage, working sets, records beaten, muscles worked and pre-set
/// RPE. It keeps the recent training load history to state, whatever RPE is chosen, the acute / chronic ratio afterwards.
public struct SessionRecap: Sendable, Equatable {
    public var title: String
    public var startedAt: Date
    public var endedAt: Date
    public var durationMinutes: Int
    public var tonnageKg: Double
    /// The validated sets, warm-up excluded.
    public var workingSets: Int
    public var beatenRecords: [BeatenRecord]
    /// 1 per working set for a primary muscle, 0.5 for a secondary one.
    public var muscleWeights: [Muscle: Double]
    /// The working sets per muscle group of the exercise, from the most worked to the least worked.
    public var setsPerGroup: [(MuscleGroup, Int)]
    /// The rounded average of the set RPEs, otherwise 7.
    public var suggestedRPE: Int
    /// The exercises of the session on a plateau that this session confirms (it counts and does not do better).
    public var plateaus: [PlateauNotice] = []
    /// The exercises that reached their goal of the day, out of those that had one: « Objectifs atteints : 4/5 exercices ».
    /// Read from the session as it is saved, like the history: a held exercise has no goal there, since its target duration
    /// is not saved.
    public var goals = GoalTally()
    /// The long-term goals reached for the first time during the session, in session order.
    public var longTermGoals: [ReachedLongTermGoal] = []
    let load: LoadHistory

    static let defaultRPE = 7

    /// « Charge de la séance : 55 min × 7 = 385. », followed by the acute / chronic ratio when the history gives one.
    public func loadSentence(rpe: Int) -> String {
        let sentence = String(localized: "Charge de la séance : \(durationMinutes) min × \(rpe) = \(durationMinutes * rpe).",
                              bundle: .module)
        let draft = WorkoutSession(startedAt: startedAt, endedAt: endedAt, kind: .strength, source: .pulse, status: .completed,
                                   title: title, overallRPE: Double(rpe), durationMinutes: Double(durationMinutes),
                                   createdAt: endedAt, updatedAt: endedAt)
        guard let acwr = TrainingLoad.acwr(sessions: load.sessions + [draft], historyStart: load.historyStart,
                                           now: endedAt, calendar: load.calendar) else { return sentence }
        let ratio = LiveSessionText.decimal(acwr.ratio)
        return sentence + " " + String(localized: "Ratio aigu / chronique après la séance : \(ratio).", bundle: .module)
    }

    public static func == (lhs: SessionRecap, rhs: SessionRecap) -> Bool {
        lhs.title == rhs.title && lhs.startedAt == rhs.startedAt && lhs.endedAt == rhs.endedAt
            && lhs.durationMinutes == rhs.durationMinutes && lhs.tonnageKg == rhs.tonnageKg && lhs.workingSets == rhs.workingSets
            && lhs.beatenRecords == rhs.beatenRecords && lhs.muscleWeights == rhs.muscleWeights
            && lhs.setsPerGroup.elementsEqual(rhs.setsPerGroup, by: { $0.0 == $1.0 && $0.1 == $1.1 })
            && lhs.suggestedRPE == rhs.suggestedRPE && lhs.plateaus == rhs.plateaus && lhs.goals == rhs.goals
            && lhs.longTermGoals == rhs.longTermGoals && lhs.load == rhs.load
    }
}

/// A plateau reported in the recap: the exercise, the calculation and a variant of the same movement plane to suggest.
public struct PlateauNotice: Sendable, Equatable {
    public var exerciseName: String
    public var plateau: ExercisePlateau
    /// A variant doable with the profile's equipment (`ReplacementPlanner`), absent from the session; `nil` without a variant.
    public var variantName: String?

    public init(exerciseName: String, plateau: ExercisePlateau, variantName: String?) {
        self.exerciseName = exerciseName
        self.plateau = plateau
        self.variantName = variantName
    }
}

/// What the acute / chronic ratio reads: the sessions of the last 28 days, and the start of the history
/// (`TrainingLoad.historyStart`, read from all sessions), which decides whether there is enough hindsight.
struct LoadHistory: Sendable, Equatable {
    var sessions: [WorkoutSession]
    var historyStart: Date?
    var calendar: Calendar

    /// From the whole history: the tests compare it with the recap's bounded read.
    init(sessions: [WorkoutSession], onboardingCompletedAt: Date?, endedAt: Date, calendar: Calendar) {
        let windowStart = Self.windowStart(endedAt: endedAt, calendar: calendar)
        self.sessions = sessions.filter { $0.startedAt >= windowStart }
        historyStart = TrainingLoad.historyStart(sessions: sessions, onboardingCompletedAt: onboardingCompletedAt)
        self.calendar = calendar
    }

    /// From the sessions of the window only (`windowStart`) and the start of the history already read from the repository.
    init(recent: [WorkoutSession], calendar: Calendar, historyStart: Date?) {
        sessions = recent
        self.historyStart = historyStart
        self.calendar = calendar
    }

    /// The start of the window the ratio reads: 28 days before the day the session ended.
    static func windowStart(endedAt: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -LoadCalculator.requiredHistoryDays, to: calendar.startOfDay(for: endedAt)) ?? endedAt
    }
}

extension SessionRecap {
    /// The recap of `draft`, the session as it would be saved, over `history` (the other saved sessions).
    /// `longTermGoals`: the long-term goals frozen at launch, still to reach; those that `draft` reaches are reported.
    static func make(draft: WorkoutSession, history: [WorkoutSession], directory: ExerciseDirectory,
                     loadKind: (ExerciseReference) -> LoadKind, load: LoadHistory, profile: UserProfile? = nil,
                     longTermGoals: [ExerciseReference: LongTermGoal] = [:]) -> SessionRecap {
        let working = draft.sets.filter { $0.setType != .warmup }
        let rpes = working.compactMap(\.rpe)
        let suggested = rpes.isEmpty ? defaultRPE : Int((rpes.reduce(0, +) / Double(rpes.count)).rounded())
        let beaten = beatenPersonalRecords(of: draft, history: history, loadKind: loadKind)
        return SessionRecap(
            title: draft.title, startedAt: draft.startedAt, endedAt: draft.endedAt ?? draft.updatedAt,
            durationMinutes: Int(draft.durationMinutes ?? 0), tonnageKg: draft.tonnageKg, workingSets: working.count,
            beatenRecords: beaten.map { record in
                BeatenRecord(exerciseName: record.exerciseName, kind: record.kind,
                             text: text(of: record, loadKind: loadKind(record.exercise)),
                             spokenText: spokenText(of: record, loadKind: loadKind(record.exercise)))
            },
            muscleWeights: muscleWeights(of: working, directory: directory),
            setsPerGroup: setsPerGroup(of: working, directory: directory),
            suggestedRPE: min(10, max(1, suggested)),
            plateaus: plateaus(of: draft, history: history, directory: directory, loadKind: loadKind, profile: profile, load: load,
                               skipping: Set(beaten.map(\.exercise))),
            goals: SessionGoals.tally(of: draft.sets, loadKind: loadKind),
            longTermGoals: reachedLongTermGoals(of: draft, goals: longTermGoals, directory: directory),
            load: load)
    }

    /// The goals of `goals` that `draft` reaches, as the detail screen finds them (`StrengthTrend.goalReachingSet`), in
    /// session order.
    private static func reachedLongTermGoals(of draft: WorkoutSession, goals: [ExerciseReference: LongTermGoal],
                                             directory: ExerciseDirectory) -> [ReachedLongTermGoal] {
        guard !goals.isEmpty else { return [] }
        var exercises: [ExerciseReference] = []
        for set in draft.sets.sorted(by: { $0.order < $1.order }) where !exercises.contains(set.exercise) {
            exercises.append(set.exercise)
        }
        return exercises.compactMap { reference in
            guard let goal = goals[reference],
                  let hit = StrengthTrend.goalReachingSet(goal, sessions: [draft], exercise: reference) else { return nil }
            let name = directory.info(reference)?.name ?? draft.sets.first { $0.id == hit.setID }?.exerciseName ?? ""
            return ReachedLongTermGoal(exerciseName: name, goal: goal)
        }
    }

    // swiftlint:disable function_parameter_count
    /// The plateaus the session confirms: the last counted session of the exercise is this one. A fatigue or deload day does
    /// not count: it reports nothing. An exercise that beats a record in the session (`skipping`) has none: the recap does
    /// not say « record » and « plateau » for the same exercise.
    private static func plateaus(of draft: WorkoutSession, history: [WorkoutSession], directory: ExerciseDirectory,
                                 loadKind: (ExerciseReference) -> LoadKind, profile: UserProfile?, load: LoadHistory,
                                 skipping: Set<ExerciseReference>) -> [PlateauNotice] {
        let working = draft.sets.filter { $0.setType != .warmup }
        var exercises: [ExerciseReference] = []
        for set in working where !exercises.contains(set.exercise) { exercises.append(set.exercise) }
        let sessions = history + [draft]
        let now = draft.endedAt ?? draft.updatedAt
        return exercises.compactMap { reference in
            guard !skipping.contains(reference),
                  let plateau = PlateauDetector.plateau(for: reference, in: sessions, loadKind: loadKind(reference), now: now,
                                                        calendar: load.calendar),
                  plateau.lastDate == draft.startedAt else { return nil }
            let name = directory.info(reference)?.name ?? working.first { $0.exercise == reference }?.exerciseName ?? ""
            let variant = ReplacementPlanner.alternatives(for: reference, directory: directory, profile: profile,
                                                          excluding: Set(exercises)).first
            return PlateauNotice(exerciseName: name, plateau: plateau, variantName: variant?.name)
        }
    }
    // swiftlint:enable function_parameter_count

    /// The records of the history and of the session, recomputed together: only the session sets that beat an already
    /// established record count, not a first pass on an exercise.
    private static func beatenPersonalRecords(of draft: WorkoutSession, history: [WorkoutSession],
                                              loadKind: (ExerciseReference) -> LoadKind) -> [PersonalRecord] {
        let result = RecordBook.compute(sessions: history + [draft], loadKind: loadKind, now: draft.updatedAt)
        return result.records.filter { $0.sessionID == draft.id && $0.setID.map(result.recordSetIDs.contains) == true }
    }

    /// « … : 72,5 kg, nouveau record de charge », « … : 1RM estimé 84 kg, nouveau record »,
    /// « … : 8 répétitions à 70 kg, nouveau record ».
    private static func text(of record: PersonalRecord, loadKind: LoadKind) -> String {
        let name = record.exerciseName
        switch record.kind {
        case .maxWeight:
            let weight = LiveSessionText.weight(record.value)
            return String(localized: "\(name) : \(weight) \(PulseUnits.current.weightSymbol), nouveau record de charge", bundle: .module)
        case .estimatedOneRepMax:
            let estimate = LiveSessionText.decimal((PulseUnits.current.displayedWeight(kilograms: record.value) * 10).rounded() / 10)
            return String(localized: "\(name) : 1RM estimé \(estimate) \(PulseUnits.current.weightSymbol), nouveau record", bundle: .module)
        case .repsAtWeight:
            let reps = Int(record.value)
            let weightKg = record.weightKg ?? 0
            let count = LiveSessionText.repetitions(reps)
            if loadKind != .external, weightKg <= 0 {
                return String(localized: "\(name) : \(count) au poids du corps, nouveau record", bundle: .module)
            }
            // Added weight and assistance are written as in the « précédent » column: « +10 », « −20 ».
            let sign = switch loadKind {
            case .external: ""
            case .bodyweight: "+"
            case .assisted: "−"
            }
            let weight = sign + LiveSessionText.weight(weightKg)
            return String(localized: "\(name) : \(count) à \(weight) \(PulseUnits.current.weightSymbol), nouveau record", bundle: .module)
        }
    }

    /// A record's text spoken in words: « … : 72,5 kilos, nouveau record de charge », « … : maximum estimé sur une répétition
    /// 84 kilos, nouveau record », « … : 8 répétitions à 70 kilos, nouveau record », « … : 8 répétitions avec un lest de 10 kilos,
    /// nouveau record ».
    static func spokenText(of record: PersonalRecord, loadKind: LoadKind) -> String {
        let name = record.exerciseName
        switch record.kind {
        case .maxWeight:
            let weight = LiveSessionText.kilosSpoken(record.value)
            return String(localized: "\(name) : \(weight), nouveau record de charge", bundle: .module)
        case .estimatedOneRepMax:
            let estimate = LiveSessionText.kilosSpoken((record.value * 10).rounded() / 10)
            return String(localized: "\(name) : maximum estimé sur une répétition \(estimate), nouveau record", bundle: .module)
        case .repsAtWeight:
            let reps = Int(record.value)
            let count = LiveSessionText.repetitions(reps)
            let weightKg = record.weightKg ?? 0
            if loadKind != .external, weightKg <= 0 {
                return String(localized: "\(name) : \(count) au poids du corps, nouveau record", bundle: .module)
            }
            let weight = LiveSessionText.kilosSpoken(weightKg)
            return switch loadKind {
            case .external: String(localized: "\(name) : \(count) à \(weight), nouveau record", bundle: .module)
            case .bodyweight: String(localized: "\(name) : \(count) avec un lest de \(weight), nouveau record", bundle: .module)
            case .assisted: String(localized: "\(name) : \(count) avec une assistance de \(weight), nouveau record", bundle: .module)
            }
        }
    }

    /// 1 per set for a primary muscle, 0.5 for a secondary one; an exercise unknown to the directory is ignored.
    static func muscleWeights(of sets: [WorkoutSet], directory: ExerciseDirectory) -> [Muscle: Double] {
        var weights: [Muscle: Double] = [:]
        for set in sets {
            guard let exercise = directory.info(set.exercise) else { continue }
            for muscle in exercise.primaryMuscles { weights[muscle, default: 0] += 1 }
            for muscle in exercise.secondaryMuscles where !exercise.primaryMuscles.contains(muscle) {
                weights[muscle, default: 0] += 0.5
            }
        }
        return weights
    }

    /// Each set counts in its exercise's group; on equal counts, the order of `MuscleGroup.allCases`.
    private static func setsPerGroup(of sets: [WorkoutSet], directory: ExerciseDirectory) -> [(MuscleGroup, Int)] {
        var counts: [MuscleGroup: Int] = [:]
        for set in sets {
            guard let exercise = directory.info(set.exercise) else { continue }
            counts[exercise.group, default: 0] += 1
        }
        return MuscleGroup.allCases
            .compactMap { group in counts[group].map { (group, $0) } }
            .enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map(\.element)
    }
}
