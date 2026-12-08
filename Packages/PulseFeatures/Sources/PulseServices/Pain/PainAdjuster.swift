import Foundation
import PulseContent
import PulseDomain

/// Ce qu'une douleur en cours a changé à la séance du jour (#245) : un exercice remplacé, ou retiré faute de remplaçant.
public struct PainChange: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case replaced(by: ExerciseReference)
        case removed
    }

    /// L'exercice prévu par le programme.
    public var exercise: ExerciseReference
    public var kind: Kind
    /// La zone douloureuse qu'il sollicite.
    public var area: PainArea

    public init(exercise: ExerciseReference, kind: Kind, area: PainArea) {
        self.exercise = exercise
        self.kind = kind
        self.area = area
    }
}

/// Retire ou remplace, dans un jour de routine, les exercices qui sollicitent une zone d'un épisode actif (#245), sans toucher au
/// programme enregistré. Pur : le contenu et les zones sont lus avant l'appel.
///
/// Seules les zones des épisodes actifs écartent un exercice : celles du profil ont déjà réglé l'adoption du programme, et un
/// exercice que l'utilisateur y a gardé malgré elles reste (la fiche de l'exercice le lui rappelle). Le remplaçant, lui, évite
/// toutes les zones à ménager (`avoiding`, profil compris) et reste faisable avec le matériel du profil (`ProgramAdopter`).
public enum PainAdjuster {
    public static func adjust(_ day: RoutineDay, activeAreas: Set<PainArea>, avoiding: Set<PainArea>, equipment: EquipmentAccess,
                              library: ContentLibrary) -> (day: RoutineDay, changes: [PainChange]) {
        guard !activeAreas.isEmpty, day.kind == .strength else { return (day, []) }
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
        // Un exercice retiré d'un super set : les numéros et les super sets restants sont remis d'aplomb.
        return (RoutineEditor.normalized(adjusted), changes)
    }
}
