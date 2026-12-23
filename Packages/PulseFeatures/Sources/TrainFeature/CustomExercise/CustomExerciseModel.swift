import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

public enum CustomExerciseError: Error, Equatable {
    /// The name is empty or a secondary muscle is also the primary muscle.
    case invalid
    /// The exercise does not exist yet: there is nothing to archive.
    case notSaved
}

/// The form of a custom exercise: creation (empty or from the import draft) or editing (spec M4 §10.3).
@MainActor
@Observable
public final class CustomExerciseModel {
    public var name: String
    public private(set) var primaryMuscle: Muscle
    public var secondaryMuscles: Set<Muscle>
    public private(set) var equipment: Equipment
    public var pattern: MovementPattern
    public private(set) var region: BodyRegion
    public var isUnilateral: Bool
    public var loadKind: LoadKind
    public var incrementKg: Double
    /// The default rest, within the bounds of a routine (`RoutineRules.rest`, in steps of `RoutineRules.restStep`). A saved value
    /// out of bounds (10 min, before the alignment) is shown brought back within bounds; it is only written when the form is
    /// saved.
    public var restSeconds: Int
    /// Compound.
    public var isCompound: Bool
    /// Held for seconds (plank): the set is logged in seconds, not in reps.
    public var tracksDuration: Bool
    public let isEditing: Bool

    @ObservationIgnored private let environment: TrainEnvironment
    @ObservationIgnored private let original: UserExercise?
    /// The fields when the form opened, to know whether it was modified.
    @ObservationIgnored private var initialFields: Fields?

    /// An empty form (machine, horizontal push, upper body, external load, 2.5 kg, 90 s), filled from the draft `draft`
    /// when there is one, or from `editing`, the exercise to modify, which wins over the draft. `name`, if not empty,
    /// replaces the name of a creation (the library search that found nothing).
    public init(environment: TrainEnvironment, draft: UserExerciseDraft?, editing: UserExercise?, name prefilledName: String = "") {
        self.environment = environment
        original = editing
        isEditing = editing != nil
        let now = environment.now()
        let seed = editing ?? draft?.userExercise(id: UUID(), now: now) ?? Self.blank(now: now)
        let trimmedPrefill = prefilledName.trimmingCharacters(in: .whitespacesAndNewlines)
        name = editing == nil && !trimmedPrefill.isEmpty ? trimmedPrefill : seed.name
        primaryMuscle = seed.primaryMuscle
        secondaryMuscles = Set(seed.secondaryMuscles)
        equipment = seed.equipment
        pattern = seed.pattern
        region = seed.region
        isUnilateral = seed.isUnilateral
        loadKind = seed.loadKind
        incrementKg = seed.defaultIncrementKg
        restSeconds = RoutineRules.routineRest(seed.defaultRestSeconds)
        isCompound = seed.isCompound
        tracksDuration = seed.tracksDuration
        initialFields = fields
    }

    /// A name once trimmed, and secondary muscles that do not include the primary one.
    public var canSave: Bool {
        !trimmedName.isEmpty && !secondaryMuscles.contains(primaryMuscle)
    }

    /// True if a field differs from what it was when the form opened.
    public var hasChanges: Bool {
        fields != initialFields
    }

    /// The primary muscle; it leaves the secondary muscles.
    public func setPrimaryMuscle(_ muscle: Muscle) {
        primaryMuscle = muscle
        secondaryMuscles.remove(muscle)
    }

    /// The equipment; the increment and rest that still matched the suggestion of the old choice follow the new one.
    public func setEquipment(_ newValue: Equipment) {
        follow(equipment: newValue, region: region)
    }

    /// The body region; same rules as for the equipment.
    public func setRegion(_ newValue: BodyRegion) {
        follow(equipment: equipment, region: newValue)
    }

    /// Saves the exercise (new, or the same `id` if modified) and returns it. A changed load type changes what the sets already
    /// saved are worth (an external load becomes a added weight or an assistance): records are recomputed, and the tabs that show
    /// records and tonnage reload. If the recomputation fails, the error is thrown: the exercise is saved, and « Enregistrer »
    /// again redoes the recomputation.
    public func save() async throws -> UserExercise {
        guard canSave else { throw CustomExerciseError.invalid }
        let now = environment.now()
        let exercise = UserExercise(
            id: original?.id ?? UUID(), name: trimmedName, primaryMuscle: primaryMuscle,
            secondaryMuscles: Muscle.allCases.filter { secondaryMuscles.contains($0) }, equipment: equipment, pattern: pattern,
            region: region, isUnilateral: isUnilateral, defaultIncrementKg: incrementKg, defaultRestSeconds: restSeconds,
            loadKind: loadKind, isCompound: isCompound, tracksDuration: tracksDuration, isArchived: original?.isArchived ?? false,
            createdAt: original?.createdAt ?? now, updatedAt: now)
        try await environment.userExercises.save(exercise)
        if let original, original.loadKind != loadKind {
            // The exercise is saved: the other tabs reload, even if the recomputation of the records fails.
            defer { environment.onDataChanged() }
            _ = try await environment.records.recomputeAll()
        }
        return exercise
    }

    /// Archives the modified exercise: it is no longer offered, but its old sets still name it.
    public func archive() async throws {
        guard var exercise = original else { throw CustomExerciseError.notSaved }
        exercise.isArchived = true
        exercise.updatedAt = environment.now()
        try await environment.userExercises.save(exercise)
    }

    // MARK: - Internal

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// All the fields of the form, comparable in one go.
    private struct Fields: Equatable {
        var name: String
        var primaryMuscle: Muscle
        var secondaryMuscles: Set<Muscle>
        var equipment: Equipment
        var pattern: MovementPattern
        var region: BodyRegion
        var isUnilateral: Bool
        var loadKind: LoadKind
        var incrementKg: Double
        var restSeconds: Int
        var isCompound: Bool
        var tracksDuration: Bool
    }

    private var fields: Fields {
        Fields(name: name, primaryMuscle: primaryMuscle, secondaryMuscles: secondaryMuscles, equipment: equipment, pattern: pattern,
               region: region, isUnilateral: isUnilateral, loadKind: loadKind, incrementKg: incrementKg, restSeconds: restSeconds,
               isCompound: isCompound, tracksDuration: tracksDuration)
    }

    private static func blank(now: Date) -> UserExercise {
        UserExercise(name: "", primaryMuscle: .chest, secondaryMuscles: [], equipment: .machine, pattern: .horizontalPush,
                     region: .upper, isUnilateral: false, defaultIncrementKg: suggestedIncrement(.machine, .upper),
                     defaultRestSeconds: suggestedRest(.machine, .upper), createdAt: now, updatedAt: now)
    }

    private func follow(equipment newEquipment: Equipment, region newRegion: BodyRegion) {
        if incrementKg == Self.suggestedIncrement(equipment, region) {
            incrementKg = Self.suggestedIncrement(newEquipment, newRegion)
        }
        if restSeconds == Self.suggestedRest(equipment, region) {
            restSeconds = Self.suggestedRest(newEquipment, newRegion)
        }
        equipment = newEquipment
        region = newRegion
    }

    /// 5 kg for the barbell on the lower body, 2.5 kg elsewhere (the bundled content does the same).
    private static func suggestedIncrement(_ equipment: Equipment, _ region: BodyRegion) -> Double {
        equipment == .barbell && region == .lower ? 5 : 2.5
    }

    /// 3 min for the barbell on the lower body, 2 min for the barbell elsewhere, 1 min for the core, the cable, the EZ bar,
    /// the band and bodyweight, 90 s otherwise.
    private static func suggestedRest(_ equipment: Equipment, _ region: BodyRegion) -> Int {
        switch (equipment, region) {
        case (.barbell, .lower): 180
        case (.barbell, _): 120
        case (_, .core), (.cable, _), (.ezBar, _), (.band, _), (.bodyweight, _): 60
        default: 90
        }
    }
}
