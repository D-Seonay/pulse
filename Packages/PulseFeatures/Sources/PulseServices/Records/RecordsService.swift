import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Recalcule les records personnels depuis tout l'historique (spec M4 §8.2) : après un import, une suppression ou une séance
/// corrigée ; une séance qui s'ajoute ne recalcule que ses exercices. Ses recalculs passent l'un après l'autre par la même
/// file, pour qu'aucun n'écrive les records d'un historique qu'un autre est en train de relire.
public final class RecordsService: Sendable {
    private let workouts: any WorkoutRepository
    private let records: any PersonalRecordRepository
    private let userExercises: any UserExerciseRepository
    private let library: ContentLibrary
    private let now: @Sendable () -> Date
    private let queue = SerialTaskQueue()

    public init(workouts: any WorkoutRepository, records: any PersonalRecordRepository, userExercises: any UserExerciseRepository,
                library: ContentLibrary, now: @escaping @Sendable () -> Date) {
        self.workouts = workouts
        self.records = records
        self.userExercises = userExercises
        self.library = library
        self.now = now
    }

    /// Remplace les records par ceux de l'historique, puis réenregistre les seules séances terminées ou abandonnées dont une série
    /// gagne ou perd sa marque de record. Rend le nombre de records.
    public func recomputeAll() async throws -> Int {
        try await queue.run { try await self.recompute(only: nil) }
    }

    /// Le même recalcul pour ces seuls `exercises`, quand une séance s'ajoute (#214) : les records d'un exercice ne dépendent
    /// que des séances qui le contiennent, lues ici sans le reste de l'historique. Les records et les marques des autres
    /// exercices ne sont pas touchés : le résultat est celui de `recomputeAll` tant qu'ils étaient à jour, ce que garantissent
    /// l'import, la suppression et la correction, qui recalculent tout. Rend le nombre de records de ces exercices.
    public func recompute(exercises: Set<ExerciseReference>) async throws -> Int {
        guard !exercises.isEmpty else { return 0 }
        return try await queue.run { try await self.recompute(only: exercises) }
    }

    /// `exercises` : les exercices recalculés, `nil` pour tous. Une séance lue pour un exercice porte aussi les séries des
    /// autres, dont l'historique est alors incomplet : leurs records et leurs marques sont écartés du résultat.
    private func recompute(only exercises: Set<ExerciseReference>?) async throws -> Int {
        let sessions = if let exercises {
            try await workouts.sessions(containing: exercises, from: .distantPast, to: .distantFuture)
        } else {
            try await workouts.sessions(from: .distantPast, to: .distantFuture)
        }
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let now = now()
        let result = RecordBook.compute(sessions: sessions, loadKind: directory.loadKind(of:), now: now)
        let kept = result.records.filter { exercises?.contains($0.exercise) ?? true }
        if let exercises {
            try await records.replace(with: kept, for: exercises)
        } else {
            try await records.replaceAll(with: kept)
        }
        for session in sessions where session.status == .completed || session.status == .abandoned {
            guard Self.marked(session, with: result.recordSetIDs, only: exercises) != session else { continue }
            // Les marques sont posées sur une copie relue à l'instant : une modification faite pendant le calcul n'est pas écrasée.
            guard let fresh = try await workouts.session(id: session.id) else { continue }
            var marked = Self.marked(fresh, with: result.recordSetIDs, only: exercises)
            guard marked != fresh else { continue }
            marked.updatedAt = now
            try await workouts.save(marked)
        }
        return kept.count
    }

    private static func marked(_ session: WorkoutSession, with recordSetIDs: Set<UUID>,
                               only exercises: Set<ExerciseReference>?) -> WorkoutSession {
        var marked = session
        for index in marked.sets.indices where exercises?.contains(marked.sets[index].exercise) ?? true {
            marked.sets[index].isPersonalRecord = recordSetIDs.contains(marked.sets[index].id)
        }
        return marked
    }
}
