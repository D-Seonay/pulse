import Foundation
import PulseContent
import PulseDomain

/// What an ongoing pain changed in the day's session (#245): an exercise replaced, or removed for lack of a replacement.
public struct PainChange: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case replaced(by: ExerciseReference)
        case removed
    }

    /// The exercise planned by the program.
    public var exercise: ExerciseReference
    public var kind: Kind
    /// The painful area it loads.
    public var area: PainArea

    public init(exercise: ExerciseReference, kind: Kind, area: PainArea) {
        self.exercise = exercise
        self.kind = kind
        self.area = area
    }
}

/// Removes or replaces, in a routine day, the exercises that load an area of an active episode (#245), without touching
/// the saved program. Pure: the content and the areas are read before the call.
///
/// Only the areas of active episodes rule out an exercise: those of the profile already settled the program adoption, and
/// an exercise the user kept there despite them stays (the exercise detail screen reminds them). The replacement avoids
/// all areas to spare (`avoiding`, profile included) and stays doable with the profile's equipment (`ProgramAdopter`).
public enum PainAdjuster {
    public static func adjust(_ day: RoutineDay, activeAreas: Set<PainArea>, avoiding: Set<PainArea>, equipment: EquipmentAccess,
                              library: ContentLibrary) -> (day: RoutineDay, changes: [PainChange]) {
        guard !activeAreas.isEmpty, day.kind == .strength, !day.isMixed else { return (day, []) }
        let adopter = ProgramAdopter(library: library)
        let avoided = Array(avoiding.union(activeAreas))
        var used = Set(day.exercises.compactMap(\.exercise.contentID))
        var changes: [PainChange] = []
        var kept: [RoutineExercise] = []
        for routineExercise in day.exercises.sorted(by: { $0.order < $1.order }) {
            guard let contentID = routineExercise.exercise.contentID, let exercise = library.exercise(id: contentID),
                  let area = PainArea.allCases.first(where: { exercise.riskAreas.contains($0) && activeAreas.contains($0) }) else {
                kept.append(routineExercise)
                continue
            }
            let replacement = adopter.substitute(contentID, equipment: equipment, painAreas: avoided, excluding: used)
            guard replacement != contentID else {
                changes.append(PainChange(exercise: routineExercise.exercise, kind: .removed, area: area))
                continue
            }
            used.insert(replacement)
            var replaced = routineExercise
            replaced.exercise = .content(id: replacement)
            kept.append(replaced)
            changes.append(PainChange(exercise: routineExercise.exercise, kind: .replaced(by: replaced.exercise), area: area))
        }
        guard !changes.isEmpty else { return (day, []) }
        var adjusted = day
        adjusted.exercises = kept
        // An exercise removed from a superset: the numbers and the remaining supersets are set straight again.
        return (RoutineEditor.normalized(adjusted), changes)
    }
}
