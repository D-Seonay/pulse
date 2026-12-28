import Foundation
import PulseContent
import PulseDomain

/// Copies a bundled program template into the user's program, adapted to their equipment, their painful areas and their rest
/// days.
public struct ProgramAdopter: Sendable {
    private let library: ContentLibrary
    /// The content directory: it says which template sessions are « jambes lourdes » (heavy legs) when runs need to be placed.
    private let directory: ExerciseDirectory

    public init(library: ContentLibrary) {
        self.library = library
        directory = ExerciseDirectory(library: library, userExercises: [])
    }

    /// Without `split`, the template is copied as is (the program editor). With the week split the onboarding asks for:
    /// - a template that can shorten (`canBeShortened`) places only its first strength routines, as many as the split asks for
    ///   and at least one; the others stay in the program, outside the week. Other templates are adopted whole;
    /// - the missing runs are placed by `RunDayPlanner`, once the week is slid off the mandatory rests, never exceeding the
    ///   requested sessions per week nor moving a strength session.
    public func adopt(_ template: ProgramTemplate, equipment: EquipmentAccess, painAreas: [PainArea],
                      restWeekdays: [Weekday], split: WeekSplit? = nil, now: Date) -> Program {
        var program = Program(template: template, now: now)
        program.days = program.days.map { day in
            var day = day
            if let circuit = day.mixedCircuit { day.exercises = fallbackExercises(for: circuit) }
            var used = Set(day.exercises.compactMap(\.exercise.contentID))
            day.exercises = day.exercises.map { routineExercise in
                guard case .content(let original) = routineExercise.exercise else { return routineExercise }
                let replacement = substitute(original, equipment: equipment, painAreas: painAreas, excluding: used)
                guard replacement != original else { return routineExercise }
                used.remove(original)
                used.insert(replacement)
                var replaced = sameUnit(routineExercise, from: original, to: replacement)
                replaced.exercise = .content(id: replacement)
                return replaced
            }
            return day
        }
        if let split, template.canBeShortened {
            // At least one session: a strength template picked by hand keeps strength, even with the slider all the way up.
            program.weekLayout = WeekLayoutArranger.keeping(strengthDays: max(1, split.strength), of: program)
        }
        program.weekLayout = WeekLayoutArranger.arrange(program.weekLayout, restWeekdays: restWeekdays)
        program.sessionsPerWeek = program.weekLayout.compactMap { $0 }.count
        guard let split else { return program }
        return RunDayPlanner.adding(runs: split.runs, upTo: split.sessions, to: program, restWeekdays: restWeekdays,
                                    directory: directory)
    }

    /// The strength list older app versions show for a mixed day (they ignore the circuit): one single-set exercise per distinct
    /// station, in order of appearance, runs excluded. The range is a single value that passes the routine rules: 60 s for a timed
    /// exercise, otherwise the target repetitions capped at the reps maximum (15 when the target is not in repetitions).
    private func fallbackExercises(for circuit: MixedCircuit) -> [RoutineExercise] {
        var seen = Set<String>()
        let stations = circuit.steps.filter { !$0.isRun && seen.insert($0.exerciseID).inserted }
        return stations.enumerated().map { position, step in
            let value: Int
            if library.exercise(id: step.exerciseID)?.tracksDuration ?? false {
                value = 60
            } else if case .reps(let reps) = step.target {
                value = max(RoutineRules.reps.lowerBound, min(reps, RoutineRules.reps.upperBound))
            } else {
                value = 15
            }
            return RoutineExercise(order: position, exercise: .content(id: step.exerciseID), sets: 1, repsMin: value,
                                   repsMax: value, targetRPE: 8, restSeconds: 60)
        }
    }

    /// The exercise itself if it fits; otherwise the first acceptable replacement (its alternatives, then the active exercises
    /// of the same movement pattern); failing that, the original exercise.
    public func substitute(_ exerciseID: String, equipment: EquipmentAccess, painAreas: [PainArea],
                           excluding used: Set<String>) -> String {
        guard let exercise = library.exercise(id: exerciseID),
              !isSuitable(exercise, equipment: equipment, painAreas: painAreas) else { return exerciseID }
        let samePattern = library.activeExercises.filter { $0.pattern == exercise.pattern }.map(\.id)
        for candidateID in exercise.alternatives + samePattern where candidateID != exerciseID && !used.contains(candidateID) {
            if let candidate = library.exercise(id: candidateID), !candidate.retired,
               isSuitable(candidate, equipment: equipment, painAreas: painAreas) {
                return candidateID
            }
        }
        return exerciseID
    }

    /// `exercise` as is when the replacement counts like the original exercise; otherwise (seconds versus reps), the range of an
    /// added exercise, with no per-set ranges: 40–60 s of farmer's carry is not 40–60 burpees.
    private func sameUnit(_ exercise: RoutineExercise, from original: String, to replacement: String) -> RoutineExercise {
        let timed = library.exercise(id: replacement)?.tracksDuration ?? false
        guard (library.exercise(id: original)?.tracksDuration ?? false) != timed else { return exercise }
        let range = RoutineEditor.defaultRange(tracksDuration: timed)
        var reset = exercise
        reset.repsMin = range.lowerBound
        reset.repsMax = range.upperBound
        reset.setTargets = nil
        return reset
    }

    private func isSuitable(_ exercise: Exercise, equipment: EquipmentAccess, painAreas: [PainArea]) -> Bool {
        equipment.allowedEquipment.contains(exercise.equipment) && exercise.riskAreas.allSatisfy { !painAreas.contains($0) }
    }
}
