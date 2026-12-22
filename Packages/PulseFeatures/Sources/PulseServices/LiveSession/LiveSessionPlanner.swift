import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Transforme un lancement en séance prête à saisir : séries d'échauffement, charges proposées série par série, « précédent »,
/// « Dernière fois » et la ligne du jour (spec M4 §8.1, §8.3, §14.3). Pure : l'historique et les réglages sont lus avant l'appel.
public enum LiveSessionPlanner {
    /// L'incrément d'un exercice que l'annuaire ne connaît pas, sans réglage.
    static let fallbackIncrementKg = 2.5
    static let fallbackRestSeconds = 90
    static let addedTargetRPE = 8.0

    private struct Context {
        var directory: ExerciseDirectory
        var profile: UserProfile?
        var policy: ProgressionPolicy
        /// Le facteur des charges externes proposées : 0,9 pendant une semaine de décharge.
        var loadFactor = 1.0
        /// Le début de la séance, d'où se compte la pause depuis la dernière fois, en jours de `calendar`.
        var start: Date
        var calendar: Calendar
        /// Les exercices en plateau (`PlateauDetector`) : leurs charges baissent de 10 % (`LoadDropRule`).
        var plateaus: Set<ExerciseReference> = []
        /// Les exercices qui reviennent après la guérison d'une douleur qui les avait écartés (#245) : leurs charges baissent de
        /// 10 % (`LoadDropRule`).
        var painReturns: Set<ExerciseReference> = []
        /// The exercises back for the first time after an illness break (`IllnessReturn`): their loads drop by 10 %.
        var illnessReturns: Set<ExerciseReference> = []
    }

    // swiftlint:disable function_parameter_count
    /// `recent` : les dernières séances de chaque exercice (`WorkoutRepository.recentSessions`), d'où se lisent la baisse des
    /// charges après une pause ou des échecs répétés (`LoadDropRule`), la séance d'avant « la dernière fois » (un maximum à un
    /// RPE dur déjà confirmé) et la note reprise de la dernière fois. La pause se compte en jours de `calendar`. `plateaus` :
    /// les exercices en plateau (`PlateauDetector.plateaus`), dont les charges baissent ; `painReturns` : ceux qui reviennent
    /// après une douleur guérie (`PainRules.returningArea`), dont les charges baissent aussi. The exercises back for the first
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
        // Les muscles principaux déjà travaillés : un exercice qui en reprend un n'est pas échauffé une seconde fois.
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
    /// Un exercice ajouté en séance : 3 séries de 8 à 12 répétitions (30 à 60 s s'il est tenu), au repos par défaut de
    /// l'exercice, sinon à celui du profil. `workedMuscles` : les muscles principaux des exercices déjà dans la séance.
    /// `routineExercise` remplace ces séries par défaut (le remplacement reprend celles de l'exercice remplacé). `loadFactor`
    /// baisse les charges externes proposées comme au lancement : 0,9 dans une séance lancée en décharge. `recent` et `now`
    /// donnent la baisse après une pause ou des échecs répétés, et la note reprise, comme au lancement ; `plateau`, la baisse
    /// d'un exercice en plateau ; `painReturn`, celle d'un exercice qui revient après une douleur guérie.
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
        // Une machine de cardio ne progresse pas d'elle-même : Pulse reprend la durée de la dernière fois, sans lest ni baisse.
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
        // Une baisse remplace la hausse : ni la raison de la hausse, ni « Même charge ».
        let loadAdjustment = dropped.drop == nil ? proposal.loadAdjustment : nil
        let working = workingSets(dropped.sets, lastSets: lastSets, loadKind: loadKind, tracksDuration: tracksDuration)
        var loadDrop = dropped.drop
        loadDrop?.setIDs = working.map(\.id)
        let warmupPlan = warmupPlan(info: info, settings: settings, rounding: rounding, context: context,
                                    workedMuscles: workedMuscles)
        let sets = LiveSessionPlanner.warmupSets(firstWorkingKg: working.first?.proposed.weightKg, plan: warmupPlan,
                                                 incrementKg: incrementKg) + working
        // RPE coupé (issue #153) : ni plafond de RPE, ni « RPE 7 max » dans la note du jour.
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

    /// Les séries de travail du jour, chacune avec sa série de la dernière fois et son objectif figé.
    private static func workingSets(_ proposed: [ProposedSet], lastSets: [WorkoutSet], loadKind: LoadKind,
                                    tracksDuration: Bool) -> [LiveSet] {
        proposed.enumerated().map { index, proposed in
            let before = index < lastSets.count ? lastSets[index] : nil
            var set = LiveSet(proposed: proposed,
                              previous: LiveSessionText.previous(before, loadKind: loadKind, tracksDuration: tracksDuration),
                              previousSpoken: LiveSessionText.previousSpoken(before, loadKind: loadKind,
                                                                             tracksDuration: tracksDuration))
            // L'objectif du jour se fige ici ; aucun au premier passage sur l'exercice (Overload, `SPEC.md` §7.10).
            set.goal = lastSets.isEmpty ? nil : proposed
            return set
        }
    }

    /// L'échauffement automatique d'un exercice à charge externe compté en répétitions, s'il y a lieu (spec M4 §8.3).
    private static func warmupPlan(info: ExerciseInfo?, settings: ExerciseSettings?, rounding: WeightRounding, context: Context,
                                   workedMuscles: Set<Muscle>) -> LiveWarmupPlan? {
        let primaryMuscles = Set(info?.primaryMuscles ?? [])
        let warms = (info?.loadKind ?? .external) == .external && !(info?.tracksDuration ?? false) && WarmupPlanner.isEligible(
            autoWarmupEnabled: context.profile?.autoWarmupEnabled ?? false, isCompound: info?.isCompound ?? false,
            warmupSetCount: settings?.warmupSetCount, primaryMuscleAlreadyWorked: !primaryMuscles.isDisjoint(with: workedMuscles))
        return warms ? LiveWarmupPlan(rounding: rounding, maxCount: settings?.warmupSetCount) : nil
    }

    /// Les séries d'échauffement proposées avant une première série de travail à `firstWorkingKg` ; aucune sans plan ou sans
    /// charge de travail connue (un exercice sans historique).
    static func warmupSets(firstWorkingKg: Double?, plan: LiveWarmupPlan?, incrementKg: Double) -> [LiveSet] {
        guard let plan, let firstWorkingKg else { return [] }
        return WarmupPlanner.sets(firstWorkingKg: firstWorkingKg, rounding: plan.rounding, incrementKg: incrementKg,
                                  maxCount: plan.maxCount).map { warmup in
            let proposed = ProposedSet(weightKg: warmup.weightKg, reps: warmup.reps)
            return LiveSet(setType: .warmup, proposed: proposed, weightKg: warmup.weightKg, reps: warmup.reps)
        }
    }

    /// Les charges de `sets` multipliées par `factor`, arrondies au plus près comme les autres charges ; inchangées à 1.
    static func scaled(_ sets: [ProposedSet], by factor: Double, increment: Double, rounding: WeightRounding) -> [ProposedSet] {
        guard factor != 1 else { return sets }
        return sets.map { set in
            var lowered = set
            lowered.weightKg = set.weightKg.map { PlateRounding.nearestLoad($0 * factor, increment: increment, rounding: rounding) }
            return lowered
        }
    }

    /// Aux disques déclarés sur la barre de l'exercice (retenue dans `settings`, sinon devinée), à l'incrément ailleurs ou sans
    /// disques connus.
    static func rounding(for info: ExerciseInfo?, profile: UserProfile?, settings: ExerciseSettings? = nil) -> WeightRounding {
        guard let bar = info?.barType(chosen: settings?.barType), let profile,
              let smallest = profile.availablePlatesKg.filter({ $0 > 0 }).min() else {
            return .increment
        }
        return .plates(barKg: profile.barWeightKg(for: bar), smallestPlateKg: smallest)
    }

    // swiftlint:disable function_parameter_count
    /// La proposition du jour. RPE coupé (issue #153) : la progression l'ignore. Progression coupée (par le réglage, ou pour une
    /// machine de cardio) : la dernière fois, sans hausse.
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

    /// Sans progression : chaque série reprend la même série de la dernière fois (à défaut la dernière), sinon le bas de la
    /// fourchette de la routine, sans charge.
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
