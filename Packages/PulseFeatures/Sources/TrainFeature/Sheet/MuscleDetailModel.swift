import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// La fiche d'un muscle : où il se trouve, ce qu'il fait, comment le cibler, les exercices qui le travaillent et ses séries des
/// 7 derniers jours.
@MainActor
@Observable
public final class MuscleDetailModel {
    public let muscle: Muscle
    /// Les exercices où il est principal : ceux dont il est le premier muscle d'abord, puis l'ordre alphabétique.
    public private(set) var primaryExercises: [ExerciseInfo] = []
    /// Les exercices où il aide sans être principal.
    public private(set) var secondaryExercises: [ExerciseInfo] = []
    /// Les séries pondérées des 7 derniers jours ; nul tant qu'elles ne sont pas lues ou si la lecture échoue.
    public private(set) var weeklySets: Double?

    @ObservationIgnored private let environment: TrainEnvironment

    public init(environment: TrainEnvironment, muscle: Muscle) {
        self.environment = environment
        self.muscle = muscle
        apply(ExerciseDirectory(library: environment.library, userExercises: []))
    }

    public var guide: MuscleGuide { muscle.guide }

    public func load() async {
        let userExercises = (try? await environment.userExercises.all(includeArchived: false)) ?? []
        let directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
        apply(directory)
        let now = environment.now()
        let start = MuscleWeekLoad.windowStart(now: now, calendar: environment.calendar)
        if let sessions = try? await environment.workouts.sessions(from: start, to: .distantFuture) {
            weeklySets = MuscleWeekLoad.sets(for: muscle, in: sessions, directory: directory, now: now,
                                             calendar: environment.calendar)
        }
    }

    /// La fiche d'un exercice de la liste.
    public func sheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        ExerciseSheetModel(environment: environment, reference: reference)
    }

    private func apply(_ directory: ExerciseDirectory) {
        let muscle = muscle
        primaryExercises = directory.active.filter { $0.primaryMuscles.contains(muscle) }.sorted { lhs, rhs in
            let leftMain = lhs.primaryMuscles.first == muscle
            if leftMain != (rhs.primaryMuscles.first == muscle) { return leftMain }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        secondaryExercises = directory.active
            .filter { $0.secondaryMuscles.contains(muscle) && !$0.primaryMuscles.contains(muscle) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
