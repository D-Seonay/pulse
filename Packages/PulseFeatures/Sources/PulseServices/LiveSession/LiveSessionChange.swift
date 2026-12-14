import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Un geste sur la séance en cours (spec M4 §14.3 à §14.5, §15.1). `ActiveSessionService.apply(_:)` l'applique, l'enregistre,
/// puis règle le repos, sa notification et la Live Activity. Un identifiant inconnu (série déjà supprimée…) ne change aucune
/// série ni aucun exercice.
public enum LiveSessionChange: Sendable, Equatable {
    /// Valide la série : les valeurs non modifiées prennent la proposition. Pour un exercice sans historique, la première série
    /// validée devient la proposition des séries suivantes non modifiées (spec M4 §14.5).
    case validate(exercise: UUID, set: UUID)
    case unvalidate(exercise: UUID, set: UUID)
    /// `nil` laisse une valeur telle quelle, `.some(nil)` l'efface. Changer la charge, les répétitions ou la durée marque la
    /// série modifiée ; le RPE, qui n'est jamais proposé, non. La charge d'une série de travail devient aussi la proposition
    /// des séries de travail suivantes qui portaient la même charge qu'elle, tant qu'elles ne sont ni validées ni modifiées ;
    /// les répétitions et la durée ne se reportent jamais.
    case edit(exercise: UUID, set: UUID, weightKg: Double?? = nil, reps: Int?? = nil, durationSeconds: Int?? = nil,
              rpe: Double?? = nil)
    /// La distance d'une série de cardio, en mètres ; `nil` l'efface, une distance négative est ignorée. Jamais proposée, elle
    /// ne marque pas la série modifiée.
    case setDistance(exercise: UUID, set: UUID, meters: Double?)
    case setType(exercise: UUID, set: UUID, SetType)
    /// Ajoute une série qui reprend les valeurs de la dernière, sans objectif du jour.
    case addSet(exercise: UUID)
    case deleteSet(exercise: UUID, set: UUID)
    case addExercises([LiveExercise])
    case removeExercise(UUID)
    /// Déplace l'exercice de `by` places, dans les limites de la séance.
    case moveExercise(UUID, by: Int)
    /// Une note vide efface la note.
    case setNote(exercise: UUID, String?)
    /// Un incrément nul ou négatif est ignoré.
    case setIncrement(exercise: UUID, Double)
    /// Le nombre de séries d'échauffement de l'exercice ; `nil` revient à l'automatique (spec M4 §19.1).
    case setWarmupCount(exercise: UUID, Int?)
    /// La charge de toutes les séries de travail pas encore validées de l'exercice, marquées modifiées (le ±2,5 kg du
    /// calculateur de disques, spec M4 §19.2). Une charge négative est ignorée.
    case setRemainingLoad(exercise: UUID, weightKg: Double)
    /// Remet les charges d'avant la baisse du jour (`LiveExercise.loadDrop`) sur les séries de travail ni validées ni
    /// modifiées, recalcule l'échauffement, et retire la ligne de la baisse.
    case restoreLoads(exercise: UUID)
    /// Remplace l'exercice (spec M4 §19.3) : ses séries validées restent, les autres disparaissent, et `replacement` se place
    /// juste après lui. Un exercice sans série validée laisse toute sa place au remplaçant. Sans effet si le remplaçant est
    /// déjà dans la séance ou si l'exercice n'a plus de série de travail à faire.
    case replaceExercise(UUID, with: LiveExercise)
    case restMinus30
    case restPlus30
    case skipRest
}

extension LiveSession {
    /// Applique les changements de séries et d'exercices. Le repos est réglé à part (`ActiveSessionService+Rest`).
    mutating func applyStructure(_ change: LiveSessionChange, now: Date) {
        switch change {
        case .validate, .unvalidate, .edit, .setDistance, .setType, .addSet, .deleteSet:
            applySetChange(change, now: now)
        case .addExercises, .removeExercise, .moveExercise, .replaceExercise:
            applyExerciseChange(change)
        case .setNote, .setIncrement, .setWarmupCount, .setRemainingLoad, .restoreLoads:
            applyExerciseSetting(change)
        case .restMinus30, .restPlus30, .skipRest:
            return
        }
    }

    private mutating func applySetChange(_ change: LiveSessionChange, now: Date) {
        switch change {
        case let .validate(exercise, set):
            validate(exercise: exercise, set: set, now: now)
        case let .unvalidate(exercise, set):
            updateSet(set, of: exercise) { $0.completedAt = nil }
        case let .edit(exercise, set, weightKg, reps, durationSeconds, rpe):
            let previousWeight = self.set(set, of: exercise)?.weightKg
            updateSet(set, of: exercise) { $0.edit(weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, rpe: rpe) }
            guard let weightKg else { return }
            updateExercise(exercise) {
                $0.carryLoad(weightKg, from: set, replacing: previousWeight)
                $0.refreshWarmups(afterEditing: set)
            }
        case let .setDistance(exercise, set, meters):
            guard (meters ?? 0) >= 0 else { return }
            updateSet(set, of: exercise) { $0.distanceMeters = meters }
        case let .setType(exercise, set, type):
            updateSet(set, of: exercise) { $0.setType = type }
        case let .addSet(exercise):
            updateExercise(exercise) { $0.sets.append(Self.copy(of: $0.sets.last)) }
        case let .deleteSet(exercise, set):
            updateExercise(exercise) { $0.sets.removeAll { $0.id == set } }
        default:
            return
        }
    }

    private mutating func applyExerciseChange(_ change: LiveSessionChange) {
        switch change {
        case let .addExercises(added):
            exercises.append(contentsOf: added)
        case let .removeExercise(exercise):
            exercises.removeAll { $0.id == exercise }
        case let .moveExercise(exercise, offset):
            move(exercise, by: offset)
        case let .replaceExercise(exercise, replacement):
            replace(exercise, with: replacement)
        default:
            return
        }
    }

    /// La note, l'incrément, l'échauffement ou la charge restante d'un exercice.
    private mutating func applyExerciseSetting(_ change: LiveSessionChange) {
        switch change {
        case let .setNote(exercise, note):
            let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            updateExercise(exercise) { $0.note = trimmed.isEmpty ? nil : trimmed }
        case let .setIncrement(exercise, incrementKg):
            guard incrementKg > 0 else { return }
            updateExercise(exercise) { $0.incrementKg = incrementKg }
        case let .setWarmupCount(exercise, count):
            updateExercise(exercise) { $0.setWarmupCount(count) }
        case let .setRemainingLoad(exercise, weightKg):
            guard weightKg >= 0 else { return }
            updateExercise(exercise) { $0.setRemainingLoad(weightKg) }
        case let .restoreLoads(exercise):
            updateExercise(exercise) { $0.restoreLoads() }
        default:
            return
        }
    }

    /// La série, si l'exercice et la série existent encore.
    func set(_ set: UUID, of exercise: UUID) -> LiveSet? {
        exercises.first { $0.id == exercise }?.sets.first { $0.id == set }
    }

    private mutating func validate(exercise exerciseID: UUID, set setID: UUID, now: Date) {
        guard let exerciseIndex = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[exerciseIndex].sets.firstIndex(where: { $0.id == setID }),
              exercises[exerciseIndex].sets[setIndex].completedAt == nil else { return }
        var exercise = exercises[exerciseIndex]
        var set = exercise.sets[setIndex]
        if !set.isEdited {
            set.weightKg = set.proposed.weightKg
            set.reps = set.proposed.reps
            set.durationSeconds = set.proposed.durationSeconds
        }
        set.completedAt = now
        // Sans historique, la première série de travail validée sert de référence aux suivantes (spec M4 §14.5).
        let seeds = exercise.lastTimeText == nil && set.setType != .warmup
            && !exercise.sets.contains { $0.completedAt != nil && $0.setType != .warmup }
        exercise.sets[setIndex] = set
        if seeds {
            let proposal = ProposedSet(weightKg: set.weightKg, reps: set.reps, durationSeconds: set.durationSeconds)
            for index in exercise.proposableSets(after: setIndex) { exercise.propose(proposal, at: index) }
        }
        exercises[exerciseIndex] = exercise
    }

    /// Une nouvelle série aux valeurs de `last`, proposées et non modifiées. Elle n'a pas d'objectif : il se fige au lancement
    /// (Overload, `SPEC.md` §7.10), et une série en bonus ne fait pas manquer l'exercice.
    private static func copy(of last: LiveSet?) -> LiveSet {
        guard let last else { return LiveSet(proposed: ProposedSet(), previous: nil) }
        let proposal = ProposedSet(weightKg: last.weightKg, reps: last.reps, durationSeconds: last.durationSeconds)
        var set = LiveSet(proposed: proposal, previous: nil)
        set.setType = last.setType
        return set
    }

    /// Un remplacement ne s'applique qu'une fois (issue #204) : un remplaçant déjà dans la séance est ignoré (double appui), de
    /// même qu'un remplaçant arrivé quand l'exercice n'a plus de série de travail à faire (un autre l'a déjà remplacé).
    /// Le remplaçant reçoit les tours de super set déjà faits par l'exercice (`LiveExercise.roundOffset`).
    private mutating func replace(_ exercise: UUID, with replacement: LiveExercise) {
        guard !exercises.contains(where: { $0.id == replacement.id }),
              let index = exercises.firstIndex(where: { $0.id == exercise }),
              exercises[index].sets.contains(where: { $0.setType != .warmup && $0.completedAt == nil }) else { return }
        exercises[index].sets.removeAll { $0.completedAt == nil }
        // Dans un super set, le remplaçant reprend le rang de l'exercice : ses tours déjà faits comptent, et la série suivante,
        // le repos et la Live Activity suivent le tour en cours.
        var replacement = replacement
        let doneRounds = (exercises[index].roundOffset ?? 0) + exercises[index].sets.count(where: { $0.setType != .warmup })
        replacement.roundOffset = doneRounds > 0 ? doneRounds : nil
        if exercises[index].sets.isEmpty {
            exercises[index] = replacement
        } else {
            exercises.insert(replacement, at: index + 1)
        }
    }

    private mutating func move(_ exercise: UUID, by offset: Int) {
        guard let from = exercises.firstIndex(where: { $0.id == exercise }) else { return }
        let to = min(max(from + offset, 0), exercises.count - 1)
        guard to != from else { return }
        exercises.insert(exercises.remove(at: from), at: to)
    }

    private mutating func updateExercise(_ exercise: UUID, _ update: (inout LiveExercise) -> Void) {
        guard let index = exercises.firstIndex(where: { $0.id == exercise }) else { return }
        update(&exercises[index])
    }

    private mutating func updateSet(_ set: UUID, of exercise: UUID, _ update: (inout LiveSet) -> Void) {
        updateExercise(exercise) { exercise in
            guard let index = exercise.sets.firstIndex(where: { $0.id == set }) else { return }
            update(&exercise.sets[index])
        }
    }
}

private extension LiveExercise {
    /// Les séries de travail après `index` dont Pulse peut encore changer la proposition : ni validées, ni modifiées à la main.
    func proposableSets(after index: Int) -> [Int] {
        sets.indices.dropFirst(index + 1).filter {
            !sets[$0].isEdited && sets[$0].completedAt == nil && sets[$0].setType != .warmup
        }
    }

    /// Remplace la proposition d'une série non modifiée : ses valeurs la suivent, elle reste non modifiée. Son objectif, figé
    /// au lancement, ne change pas.
    mutating func propose(_ proposal: ProposedSet, at index: Int) {
        let set = sets[index]
        sets[index] = LiveSet(id: set.id, setType: set.setType, previous: set.previous, previousSpoken: set.previousSpoken,
                              proposed: proposal, weightKg: proposal.weightKg, reps: proposal.reps,
                              durationSeconds: proposal.durationSeconds, rpe: set.rpe, goal: set.goal)
    }

    /// Reporte la charge saisie sur la série de travail `setID` (« la machine est légère aujourd'hui, +5 kg ») : les séries de
    /// travail suivantes qui portaient `previous`, sa charge d'avant, la prennent pour proposition. Une série validée, modifiée
    /// à la main ou d'échauffement n'est jamais touchée, ni une série qui portait une autre charge (une montée en charge garde
    /// ses paliers). Les répétitions et la durée restent celles de chaque série.
    mutating func carryLoad(_ weightKg: Double?, from setID: UUID, replacing previous: Double?) {
        guard weightKg != previous, let index = sets.firstIndex(where: { $0.id == setID }),
              sets[index].setType != .warmup else { return }
        for next in proposableSets(after: index) where sets[next].weightKg == previous {
            var proposal = sets[next].proposed
            proposal.weightKg = weightKg
            propose(proposal, at: next)
        }
    }

    /// Change le nombre de séries d'échauffement et les recalcule, tant qu'aucune n'est validée et que la première série de
    /// travail ne l'est pas non plus. Sans plan d'échauffement (exercice que Pulse n'échauffe pas aujourd'hui), le réglage
    /// vaudra pour les prochaines séances.
    /// Pose la charge sur les séries de travail restantes, puis recalcule l'échauffement s'il suit encore la première.
    mutating func setRemainingLoad(_ weightKg: Double) {
        let remaining = sets.indices.filter { sets[$0].setType != .warmup && sets[$0].completedAt == nil }
        guard let first = remaining.first else { return }
        for index in remaining {
            sets[index].weightKg = weightKg
            sets[index].isEdited = true
        }
        refreshWarmups(afterEditing: sets[first].id)
    }

    /// Chaque série de travail planifiée reprend sa charge d'avant la baisse, retrouvée par son identité, tant qu'elle n'est
    /// ni validée ni modifiée ; une série ajoutée en séance garde la sienne. L'échauffement suit la nouvelle charge.
    mutating func restoreLoads() {
        guard let drop = loadDrop else { return }
        let working = sets.indices.filter { sets[$0].setType != .warmup }
        let loweredFirstKg = working.first.flatMap { sets[$0].weightKg }
        for (position, index) in working.enumerated() where sets[index].completedAt == nil && !sets[index].isEdited {
            if let original = drop.original(for: sets[index].id, position: position) { propose(original, at: index) }
        }
        loadDrop = nil
        restoreWarmups(loweredFirstKg: loweredFirstKg)
    }

    /// Après « Remettre », l'échauffement est refait pour la charge remise, comme au lancement : une charge plus haute peut en
    /// demander une série de plus. Seulement si les séries d'échauffement sont celles que la charge baissée proposait (ni
    /// validées, ni modifiées, ni supprimées) ; sinon, recalcul habituel sans en ajouter.
    private mutating func restoreWarmups(loweredFirstKg: Double?) {
        guard let first = sets.firstIndex(where: { $0.setType != .warmup }) else { return }
        let warmups = sets[..<first]
        let planned = LiveSessionPlanner.warmupSets(firstWorkingKg: loweredFirstKg, plan: warmupPlan, incrementKg: incrementKg)
        guard warmupPlan != nil, sets[first].completedAt == nil, warmups.count == planned.count,
              warmups.allSatisfy({ $0.setType == .warmup && $0.completedAt == nil && !$0.isEdited }),
              zip(warmups, planned).allSatisfy({ $0.weightKg == $1.weightKg }) else {
            refreshWarmups(afterEditing: sets[first].id)
            return
        }
        sets.replaceSubrange(..<first, with: LiveSessionPlanner.warmupSets(firstWorkingKg: sets[first].weightKg, plan: warmupPlan,
                                                                           incrementKg: incrementKg))
    }

    mutating func setWarmupCount(_ count: Int?) {
        guard var plan = warmupPlan else { return }
        plan.maxCount = count
        warmupPlan = plan
        guard let first = sets.firstIndex(where: { $0.setType != .warmup }), sets[first].completedAt == nil,
              sets[..<first].allSatisfy({ $0.setType == .warmup && $0.completedAt == nil }) else { return }
        let working = sets[first].weightKg ?? sets[first].proposed.weightKg
        sets.replaceSubrange(..<first, with: LiveSessionPlanner.warmupSets(firstWorkingKg: working, plan: plan,
                                                                           incrementKg: incrementKg))
    }

    /// Recalcule l'échauffement quand la charge de la première série de travail change (spec M4 §8.3), tant que cette série
    /// n'est pas validée et que les séries d'échauffement n'ont été ni validées ni modifiées. Le nombre de séries ne grandit
    /// jamais : une série d'échauffement supprimée à la main ne revient pas.
    mutating func refreshWarmups(afterEditing setID: UUID) {
        guard let plan = warmupPlan,
              let first = sets.firstIndex(where: { $0.setType != .warmup }), sets[first].id == setID,
              sets[first].completedAt == nil else { return }
        let warmups = sets[..<first].filter { $0.setType == .warmup }
        guard first == warmups.count, !warmups.isEmpty,
              warmups.allSatisfy({ !$0.isEdited && $0.completedAt == nil }) else { return }
        let fresh = LiveSessionPlanner.warmupSets(firstWorkingKg: sets[first].weightKg, plan: plan, incrementKg: incrementKg)
            .suffix(warmups.count)
        let kept = zip(warmups.suffix(fresh.count), fresh).map { old, new in
            var set = new
            set.id = old.id
            return set
        }
        sets.replaceSubrange(..<first, with: kept)
    }
}

private extension LiveSet {
    mutating func edit(weightKg: Double??, reps: Int??, durationSeconds: Int??, rpe: Double??) {
        if let weightKg { self.weightKg = weightKg }
        if let reps { self.reps = reps }
        if let durationSeconds { self.durationSeconds = durationSeconds }
        if let rpe { self.rpe = rpe }
        if weightKg != nil || reps != nil || durationSeconds != nil { isEdited = true }
    }
}
