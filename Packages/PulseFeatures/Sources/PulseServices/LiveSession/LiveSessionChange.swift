import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A gesture on the session in progress (spec M4 §14.3 to §14.5, §15.1). `ActiveSessionService.apply(_:)` applies it,
/// saves it, then sets the rest, its notification and the Live Activity. An unknown identifier (a set already deleted…)
/// changes no set and no exercise.
public enum LiveSessionChange: Sendable, Equatable {
    /// Validates the set: unedited values take the proposal. For an exercise without history, the first validated set becomes
    /// the proposal of the following unedited sets (spec M4 §14.5).
    case validate(exercise: UUID, set: UUID)
    case unvalidate(exercise: UUID, set: UUID)
    /// `nil` leaves a value as it is, `.some(nil)` clears it. Changing the load, reps or duration marks the set as edited; the
    /// RPE, which is never proposed, does not. The load of a working set also becomes the proposal of the following working
    /// sets that had the same load, as long as they are neither validated nor edited; reps and duration are never carried over.
    case edit(exercise: UUID, set: UUID, weightKg: Double?? = nil, reps: Int?? = nil, durationSeconds: Int?? = nil,
              rpe: Double?? = nil)
    /// The distance of a cardio set, in meters; `nil` clears it, a negative distance is ignored. Never proposed, it does not
    /// mark the set as edited.
    case setDistance(exercise: UUID, set: UUID, meters: Double?)
    case setType(exercise: UUID, set: UUID, SetType)
    /// Adds a set that takes the values of the last one, with no goal of the day.
    case addSet(exercise: UUID)
    case deleteSet(exercise: UUID, set: UUID)
    case addExercises([LiveExercise])
    case removeExercise(UUID)
    /// Moves the exercise by `by` places, within the limits of the session.
    case moveExercise(UUID, by: Int)
    /// An empty note clears the note.
    case setNote(exercise: UUID, String?)
    /// A zero or negative increment is ignored.
    case setIncrement(exercise: UUID, Double)
    /// The exercise's warm-up set count; `nil` goes back to automatic (spec M4 §19.1).
    case setWarmupCount(exercise: UUID, Int?)
    /// The load of all the exercise's working sets not yet validated, marked as edited (the ±2.5 kg of the plate calculator,
    /// spec M4 §19.2). A negative load is ignored.
    case setRemainingLoad(exercise: UUID, weightKg: Double)
    /// Puts back the loads from before the day's drop (`LiveExercise.loadDrop`) on the working sets neither validated nor
    /// edited, recomputes the warm-up, and removes the drop line.
    case restoreLoads(exercise: UUID)
    /// Replaces the exercise (spec M4 §19.3): its validated sets stay, the others disappear, and `replacement` goes right
    /// after it. An exercise with no validated set leaves its whole place to the replacement. No effect if the replacement is
    /// already in the session or if the exercise has no working set left to do.
    case replaceExercise(UUID, with: LiveExercise)
    case restMinus30
    case restPlus30
    case skipRest
}

extension LiveSession {
    /// Applies the set and exercise changes. The rest is set separately (`ActiveSessionService+Rest`).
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

    /// The note, increment, warm-up or remaining load of an exercise.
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

    /// The set, if the exercise and the set still exist.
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
        // Without history, the first validated working set is the reference for the following ones (spec M4 §14.5).
        let seeds = exercise.lastTimeText == nil && set.setType != .warmup
            && !exercise.sets.contains { $0.completedAt != nil && $0.setType != .warmup }
        exercise.sets[setIndex] = set
        if seeds {
            let proposal = ProposedSet(weightKg: set.weightKg, reps: set.reps, durationSeconds: set.durationSeconds)
            for index in exercise.proposableSets(after: setIndex) { exercise.propose(proposal, at: index) }
        }
        exercises[exerciseIndex] = exercise
    }

    /// A new set with the values of `last`, proposed and unedited. It has no goal: it is frozen at launch (Overload,
    /// `SPEC.md` §7.10), and a bonus set does not make the exercise miss.
    private static func copy(of last: LiveSet?) -> LiveSet {
        guard let last else { return LiveSet(proposed: ProposedSet(), previous: nil) }
        let proposal = ProposedSet(weightKg: last.weightKg, reps: last.reps, durationSeconds: last.durationSeconds)
        var set = LiveSet(proposed: proposal, previous: nil)
        set.setType = last.setType
        return set
    }

    /// A replacement applies only once (issue #204): a replacement already in the session is ignored (double tap), as is one
    /// that arrives when the exercise has no working set left to do (another already replaced it).
    /// The replacement receives the superset rounds the exercise already did (`LiveExercise.roundOffset`).
    private mutating func replace(_ exercise: UUID, with replacement: LiveExercise) {
        guard !exercises.contains(where: { $0.id == replacement.id }),
              let index = exercises.firstIndex(where: { $0.id == exercise }),
              exercises[index].sets.contains(where: { $0.setType != .warmup && $0.completedAt == nil }) else { return }
        exercises[index].sets.removeAll { $0.completedAt == nil }
        // In a superset, the replacement takes the exercise's rank: its rounds already done count, and the next set, the rest and
        // the Live Activity follow the current round.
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
    /// The working sets after `index` whose proposal Pulse can still change: neither validated nor edited by hand.
    func proposableSets(after index: Int) -> [Int] {
        sets.indices.dropFirst(index + 1).filter {
            !sets[$0].isEdited && sets[$0].completedAt == nil && sets[$0].setType != .warmup
        }
    }

    /// Replaces the proposal of an unedited set: its values follow it, it stays unedited. Its goal, frozen at launch, does not
    /// change.
    mutating func propose(_ proposal: ProposedSet, at index: Int) {
        let set = sets[index]
        sets[index] = LiveSet(id: set.id, setType: set.setType, previous: set.previous, previousSpoken: set.previousSpoken,
                              proposed: proposal, weightKg: proposal.weightKg, reps: proposal.reps,
                              durationSeconds: proposal.durationSeconds, rpe: set.rpe, goal: set.goal)
    }

    /// Carries the load typed on working set `setID` (« la machine est légère aujourd'hui, +5 kg »): the following working sets that
    /// had `previous`, its load before, take it as their proposal. A validated, hand-edited or warm-up set is never touched,
    /// nor is a set that had another load (a ramp keeps its tiers). Reps and duration stay those of each set.
    mutating func carryLoad(_ weightKg: Double?, from setID: UUID, replacing previous: Double?) {
        guard weightKg != previous, let index = sets.firstIndex(where: { $0.id == setID }),
              sets[index].setType != .warmup else { return }
        for next in proposableSets(after: index) where sets[next].weightKg == previous {
            var proposal = sets[next].proposed
            proposal.weightKg = weightKg
            propose(proposal, at: next)
        }
    }

    /// Changes the warm-up set count and recomputes them, as long as none is validated and the first working set is not
    /// either. Without a warm-up plan (an exercise Pulse does not warm up today), the setting will apply to the next sessions.
    /// Puts the load on the remaining working sets, then recomputes the warm-up if it still follows the first one.
    mutating func setRemainingLoad(_ weightKg: Double) {
        let remaining = sets.indices.filter { sets[$0].setType != .warmup && sets[$0].completedAt == nil }
        guard let first = remaining.first else { return }
        for index in remaining {
            sets[index].weightKg = weightKg
            sets[index].isEdited = true
        }
        refreshWarmups(afterEditing: sets[first].id)
    }

    /// Each planned working set takes its load from before the drop, found by its identity, as long as it is neither
    /// validated nor edited; a set added during the session keeps its own. The warm-up follows the new load.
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

    /// After « Remettre », the warm-up is redone for the restored load, like at launch: a higher load may need one more set.
    /// Only if the warm-up sets are those the lowered load proposed (neither validated, edited nor deleted); otherwise the
    /// usual recompute, without adding any.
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

    /// Recomputes the warm-up when the load of the first working set changes (spec M4 §8.3), as long as that set is not
    /// validated and the warm-up sets were neither validated nor edited. The set count never grows: a warm-up set deleted by
    /// hand does not come back.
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
