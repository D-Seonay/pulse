import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Turns a launch into a session ready to log: warm-up sets, loads proposed set by set, « précédent », « Dernière fois »
/// and the day's line (spec M4 §8.1, §8.3, §14.3). Pure: the history and settings are read before the call.
public enum LiveSessionPlanner {
    /// The increment of an exercise the directory does not know, with no setting.
    static let fallbackIncrementKg = 2.5
    static let fallbackRestSeconds = 90
    static let addedTargetRPE = 8.0

    private struct Context {
        var directory: ExerciseDirectory
        var profile: UserProfile?
        var policy: ProgressionPolicy
        /// The factor of the external loads proposed: 0.9 during a deload week.
        var loadFactor = 1.0
        /// The start of the session, from which the break since the last time is counted, in days of `calendar`.
        var start: Date
        var calendar: Calendar
        /// The exercises on a plateau (`PlateauDetector`): their loads drop by 10% (`LoadDropRule`).
        var plateaus: Set<ExerciseReference> = []
        /// The exercises that come back after the healing of a pain that had set them aside (#245): their loads drop by 10%
        /// (`LoadDropRule`).
        var painReturns: Set<ExerciseReference> = []
        /// The exercises back for the first time after an illness break (`IllnessReturn`): their loads drop by 10 %.
        var illnessReturns: Set<ExerciseReference> = []
    }

    // swiftlint:disable function_parameter_count
    /// `recent`: the last sessions of each exercise (`WorkoutRepository.recentSessions`), from which the load drop after a
    /// break or repeated failures (`LoadDropRule`), the session before « la dernière fois » (a max at a hard RPE already
    /// confirmed) and the note carried over from the last time are read. The break is counted in days of `calendar`. `plateaus`:
    /// the exercises on a plateau (`PlateauDetector.plateaus`), whose loads drop; `painReturns`: those that come back
    /// after a healed pain (`PainRules.returningArea`), whose loads drop too. The exercises back for the first
    /// time after an illness break on `profile` (`IllnessReturn`) drop too, except in a session logged afterwards.
    public static func session(for launch: SessionLaunch, directory: ExerciseDirectory,
                               history: [ExerciseReference: [WorkoutSet]], settings: [ExerciseReference: ExerciseSettings],
                               profile: UserProfile?, now: Date,
                               recent: [ExerciseReference: [RecentExerciseSession]] = [:],
                               calendar: Calendar = .current, plateaus: Set<ExerciseReference> = [],
                               painReturns: Set<ExerciseReference> = []) -> LiveSession {
        // A session logged afterwards does not come back lighter: it already took place.
        let illnessReturns = launch.past == nil
            ? IllnessReturn.exercises(recent: recent, breaks: profile?.trainingBreaks ?? [], start: now, calendar: calendar) : []
        let context = Context(directory: directory, profile: profile, policy: launch.policy, loadFactor: launch.loadFactor,
                              start: launch.past?.start ?? now, calendar: calendar, plateaus: plateaus, painReturns: painReturns,
                              illnessReturns: illnessReturns)
        let planned = Dictionary((launch.plannedDay?.exercises ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var applied = launch.applied
        var exercises: [LiveExercise] = []
        // The main muscles already worked: an exercise that repeats one is not warmed up a second time.
        var worked: Set<Muscle> = []
        for routineExercise in (launch.day?.exercises ?? []).sorted(by: { $0.order < $1.order }) {
            let reference = routineExercise.exercise
            let built = build(routineExercise, planned: planned[routineExercise.id], lastSets: history[reference] ?? [],
                              recent: recent[reference] ?? [], settings: settings[reference], context: context,
                              workedMuscles: worked)
            exercises.append(built.exercise)
            worked.formUnion(directory.info(reference)?.primaryMuscles ?? [])
            if let adjustment = built.loadAdjustment { applied.append(adjustment) }
        }
        return LiveSession(title: launch.title, startedAt: launch.past?.start ?? now, lastActionAt: now,
                           programID: launch.programID, routineDayID: launch.day?.id, appliedAdjustments: applied,
                           refusedAdjustments: launch.refused, policy: launch.policy, exercises: exercises,
                           pastEndedAt: launch.past?.end, loadFactor: launch.loadFactor == 1 ? nil : launch.loadFactor,
                           deloadStartedAt: launch.historyLimit)
    }
    // swiftlint:enable function_parameter_count

    // swiftlint:disable function_parameter_count
    /// An exercise added during the session: 3 sets of 8 to 12 reps (30 to 60 s if held), at the exercise's default rest,
    /// otherwise the profile's. `workedMuscles`: the main muscles of the exercises already in the session.
    /// `routineExercise` replaces these default sets (a replacement takes those of the replaced exercise). `loadFactor`
    /// lowers the external loads proposed like at launch: 0.9 in a session launched in deload. `recent` and `now`
    /// give the drop after a break or repeated failures, and the carried note, like at launch; `plateau`, the drop
    /// of an exercise on a plateau; `painReturn`, that of an exercise coming back after a healed pain.
    public static func exercise(_ reference: ExerciseReference, directory: ExerciseDirectory, history: [WorkoutSet],
                                settings: ExerciseSettings?, profile: UserProfile?, policy: ProgressionPolicy,
                                workedMuscles: Set<Muscle> = [], routineExercise: RoutineExercise? = nil,
                                loadFactor: Double = 1, recent: [RecentExerciseSession] = [],
                                now: Date = Date(), calendar: Calendar = .current, plateau: Bool = false,
                                painReturn: Bool = false, illnessReturn: Bool = false) -> LiveExercise {
        let info = directory.info(reference)
        let target = RoutineRules.defaultTarget(for: info)
        let restSeconds = info?.defaultRestSeconds ?? profile?.defaultRestSeconds ?? fallbackRestSeconds
        let routineExercise = routineExercise ?? RoutineExercise(
            order: 0, exercise: reference, sets: target.sets, repsMin: target.range.lowerBound, repsMax: target.range.upperBound,
            targetRPE: addedTargetRPE, restSeconds: restSeconds)
        let context = Context(directory: directory, profile: profile, policy: policy, loadFactor: loadFactor, start: now,
                              calendar: calendar, plateaus: plateau ? [reference] : [], painReturns: painReturn ? [reference] : [],
                              illnessReturns: illnessReturn ? [reference] : [])
        return build(routineExercise, planned: nil, lastSets: history, recent: recent, settings: settings, context: context,
                     workedMuscles: workedMuscles).exercise
    }
    // swiftlint:enable function_parameter_count

    private typealias Built = (exercise: LiveExercise, loadAdjustment: SessionAdjustment?)

    // swiftlint:disable:next function_parameter_count
    private static func build(_ routineExercise: RoutineExercise, planned: RoutineExercise?, lastSets: [WorkoutSet],
                              recent: [RecentExerciseSession], settings: ExerciseSettings?, context: Context,
                              workedMuscles: Set<Muscle>) -> Built {
        let info = context.directory.info(routineExercise.exercise)
        let name = info?.name ?? String(localized: "Exercice inconnu", bundle: .module)
        let loadKind = info?.loadKind ?? .external
        let tracksDuration = info?.tracksDuration ?? false
        let incrementKg = info.map { IncrementResolver.increment(for: $0, settings: settings, profile: context.profile) }
            ?? settings?.incrementKg ?? fallbackIncrementKg
        let barType = info?.barType(chosen: settings?.barType)
        let rounding = rounding(for: info, profile: context.profile, settings: settings)
        let rpeEnabled = settings?.rpeEnabled ?? true
        // A cardio machine does not progress on its own: Pulse takes the duration of the last time, with no added weight or drop.
        let isCardio = info?.pattern.isCardio ?? false
        let progressionEnabled = (settings?.progressionEnabled ?? true) && !isCardio
        let recall = Recall(recent: recent, start: context.start, calendar: context.calendar)
        let proposal = proposal(for: routineExercise, name: name, loadKind: loadKind, tracksDuration: tracksDuration,
                                progresses: progressionEnabled, lastSets: lastSets, previousSets: recall.sets(before: lastSets),
                                settings: settings, incrementKg: incrementKg, rounding: rounding, policy: context.policy)
        let scaledSets = loadKind == .external ? scaled(proposal.sets, by: context.loadFactor, increment: incrementKg,
                                                         rounding: rounding) : proposal.sets
        let drop = progressionEnabled
            ? recall.drop(for: routineExercise, tracksDuration: tracksDuration,
                          plateau: context.plateaus.contains(routineExercise.exercise),
                          painReturn: context.painReturns.contains(routineExercise.exercise),
                          illnessReturn: context.illnessReturns.contains(routineExercise.exercise))
            : nil
        let dropped = applyingDrop(drop, to: scaledSets,
                                   routineExercise: routineExercise, lastSets: lastSets, loadKind: loadKind,
                                   tracksDuration: tracksDuration, incrementKg: incrementKg, rounding: rounding,
                                   loadFactor: context.loadFactor)
        // A drop replaces the increase: neither the reason for the increase, nor « Même charge ».
        let loadAdjustment = dropped.drop == nil ? proposal.loadAdjustment : nil
        let working = workingSets(dropped.sets, lastSets: lastSets, loadKind: loadKind, tracksDuration: tracksDuration)
        var loadDrop = dropped.drop
        loadDrop?.setIDs = working.map(\.id)
        let warmupPlan = warmupPlan(info: info, settings: settings, rounding: rounding, context: context,
                                    workedMuscles: workedMuscles)
        let sets = LiveSessionPlanner.warmupSets(firstWorkingKg: working.first?.proposed.weightKg, plan: warmupPlan,
                                                 incrementKg: incrementKg) + working
        // RPE off (issue #153): neither an RPE cap, nor « RPE 7 max » in the day's note.
        let lowered = rpeEnabled && (planned.map { routineExercise.targetRPE < $0.targetRPE } ?? false)
        let exercise = LiveExercise(
            exercise: routineExercise.exercise, name: name, loadKind: loadKind, tracksDuration: tracksDuration,
            isBarbell: barType != nil, incrementKg: incrementKg, supersetGroup: routineExercise.supersetGroup,
            restSeconds: routineExercise.restSeconds, rpeCap: lowered ? routineExercise.targetRPE : nil,
            dayNote: LiveSessionText.dayNote(loadAdjustment: loadAdjustment,
                                             hasHistory: !lastSets.isEmpty && dropped.drop == nil && progressionEnabled,
                                             policy: context.policy, planned: planned, adjusted: routineExercise,
                                             asksRPE: rpeEnabled),
            lastTimeText: LiveSessionText.lastTime(lastSets, loadKind: loadKind, tracksDuration: tracksDuration),
            lastTimeSpoken: LiveSessionText.lastTimeSpoken(lastSets, loadKind: loadKind, tracksDuration: tracksDuration),
            lastTimeSetCount: lastSets.isEmpty ? nil : lastSets.count,
            note: recall.pinnedNote, sets: sets, warmupPlan: warmupPlan, loadDrop: loadDrop, barType: barType,
            rpeEnabled: rpeEnabled ? nil : false, tracksLoad: isCardio ? false : nil)
        return (exercise, loadAdjustment)
    }

    /// The day's working sets, each with its set from the last time and its frozen goal.
    private static func workingSets(_ proposed: [ProposedSet], lastSets: [WorkoutSet], loadKind: LoadKind,
                                    tracksDuration: Bool) -> [LiveSet] {
        proposed.enumerated().map { index, proposed in
            let before = index < lastSets.count ? lastSets[index] : nil
            var set = LiveSet(proposed: proposed,
                              previous: LiveSessionText.previous(before, loadKind: loadKind, tracksDuration: tracksDuration),
                              previousSpoken: LiveSessionText.previousSpoken(before, loadKind: loadKind,
                                                                             tracksDuration: tracksDuration))
            // The day's goal is frozen here; none the first time on the exercise (Overload, `SPEC.md` §7.10).
            set.goal = lastSets.isEmpty ? nil : proposed
            return set
        }
    }

    /// The automatic warm-up of an externally loaded exercise counted in reps, if applicable (spec M4 §8.3).
    private static func warmupPlan(info: ExerciseInfo?, settings: ExerciseSettings?, rounding: WeightRounding, context: Context,
                                   workedMuscles: Set<Muscle>) -> LiveWarmupPlan? {
        let primaryMuscles = Set(info?.primaryMuscles ?? [])
        let warms = (info?.loadKind ?? .external) == .external && !(info?.tracksDuration ?? false) && WarmupPlanner.isEligible(
            autoWarmupEnabled: context.profile?.autoWarmupEnabled ?? false, isCompound: info?.isCompound ?? false,
            warmupSetCount: settings?.warmupSetCount, primaryMuscleAlreadyWorked: !primaryMuscles.isDisjoint(with: workedMuscles))
        return warms ? LiveWarmupPlan(rounding: rounding, maxCount: settings?.warmupSetCount) : nil
    }

    /// The warm-up sets proposed before a first working set at `firstWorkingKg`; none without a plan or without a known
    /// working load (an exercise with no history).
    static func warmupSets(firstWorkingKg: Double?, plan: LiveWarmupPlan?, incrementKg: Double) -> [LiveSet] {
        guard let plan, let firstWorkingKg else { return [] }
        return WarmupPlanner.sets(firstWorkingKg: firstWorkingKg, rounding: plan.rounding, incrementKg: incrementKg,
                                  maxCount: plan.maxCount).map { warmup in
            let proposed = ProposedSet(weightKg: warmup.weightKg, reps: warmup.reps)
            return LiveSet(setType: .warmup, proposed: proposed, weightKg: warmup.weightKg, reps: warmup.reps)
        }
    }

    /// The loads of `sets` multiplied by `factor`, rounded to the nearest like the other loads; unchanged at 1.
    static func scaled(_ sets: [ProposedSet], by factor: Double, increment: Double, rounding: WeightRounding) -> [ProposedSet] {
        guard factor != 1 else { return sets }
        return sets.map { set in
            var lowered = set
            lowered.weightKg = set.weightKg.map { PlateRounding.nearestLoad($0 * factor, increment: increment, rounding: rounding) }
            return lowered
        }
    }

    /// To the plates declared on the exercise's bar (saved in `settings`, otherwise guessed), to the increment elsewhere or
    /// without known plates.
    static func rounding(for info: ExerciseInfo?, profile: UserProfile?, settings: ExerciseSettings? = nil) -> WeightRounding {
        guard let bar = info?.barType(chosen: settings?.barType), let profile,
              let smallest = profile.availablePlatesKg.filter({ $0 > 0 }).min() else {
            return .increment
        }
        return .plates(barKg: profile.barWeightKg(for: bar), smallestPlateKg: smallest)
    }

    // swiftlint:disable function_parameter_count
    /// The day's proposal. RPE off (issue #153): the progression ignores it. Progression off (by the setting, or for a cardio
    /// machine): the last time, with no increase.
    private static func proposal(for routineExercise: RoutineExercise, name: String, loadKind: LoadKind, tracksDuration: Bool,
                                 progresses: Bool, lastSets: [WorkoutSet], previousSets: [WorkoutSet], settings: ExerciseSettings?,
                                 incrementKg: Double, rounding: WeightRounding, policy: ProgressionPolicy) -> ExerciseProposal {
        guard progresses else {
            return ExerciseProposal(sets: heldSets(routineExercise, lastSets: lastSets, tracksDuration: tracksDuration))
        }
        let keepsRPE = settings?.rpeEnabled ?? true
        let progressionSets = keepsRPE ? lastSets : lastSets.map(withoutRPE)
        let earlierSets = keepsRPE ? previousSets : previousSets.map(withoutRPE)
        return LoadProgression.propose(exercise: routineExercise, name: name, loadKind: loadKind, tracksDuration: tracksDuration,
                                       lastSets: progressionSets, incrementKg: incrementKg, rounding: rounding, policy: policy,
                                       previousSets: earlierSets)
    }
    // swiftlint:enable function_parameter_count

    /// Without progression: each set takes the same set of the last time (the last one by default), otherwise the bottom of the
    /// routine's range, with no load.
    static func heldSets(_ routineExercise: RoutineExercise, lastSets: [WorkoutSet], tracksDuration: Bool) -> [ProposedSet] {
        (0..<max(0, routineExercise.sets)).map { index in
            let before = lastSets.indices.contains(index) ? lastSets[index] : lastSets.last
            let low = routineExercise.repRange(forSet: index).lowerBound
            return ProposedSet(weightKg: before?.actualWeightKg, reps: tracksDuration ? nil : (before?.actualReps ?? low),
                               durationSeconds: tracksDuration ? (before?.durationSeconds ?? low) : nil)
        }
    }

    private static func withoutRPE(_ set: WorkoutSet) -> WorkoutSet {
        var plain = set
        plain.rpe = nil
        return plain
    }
}
