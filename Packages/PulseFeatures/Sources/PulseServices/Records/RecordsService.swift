import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Recalcule les records personnels depuis tout l'historique (spec M4 §8.2) : après un import, une suppression ou une séance
/// corrigée ; une séance qui s'ajoute ne recalcule que ses exercices. Ses recalculs passent l'un après l'autre par la même
/// file, pour qu'aucun n'écrive les records d'un historique qu'un autre est en train de relire.
///
/// Historique partiel (#275) : sur un nouvel appareil, le premier import iCloud apporte l'historique par morceaux. Tant qu'une
/// série dont un record enregistré dépend manque (`WorkoutRepository.missingSets`), et au plus `missingSetGrace` après qu'elle
/// a été vue manquante, l'exercice de ce record est laissé tel quel : ni ses records ni ses marques ne sont réécrits, pour ne
/// pas retirer ce record ni en fonder un faux sur ce qui est déjà arrivé. L'import qui apporte la série relance le recalcul
/// (`DataChangeObserver`). Passé le délai, la série est tenue pour perdue et l'exercice se recalcule sur ce qui est là.
public final class RecordsService: Sendable {
    /// Le temps pendant lequel une série manquante est attendue.
    public static let missingSetGrace: TimeInterval = 30 * 86_400

    private let workouts: any WorkoutRepository
    private let records: any PersonalRecordRepository
    private let userExercises: any UserExerciseRepository
    private let library: ContentLibrary
    private let now: @Sendable () -> Date
    private let missingSets: any MissingSetLog
    private let queue = SerialTaskQueue()

    /// `missingSets` : depuis quand chaque série manquante est attendue ; l'app le garde dans ses préférences.
    public init(workouts: any WorkoutRepository, records: any PersonalRecordRepository, userExercises: any UserExerciseRepository,
                library: ContentLibrary, now: @escaping @Sendable () -> Date,
                missingSets: any MissingSetLog = InMemoryMissingSetLog()) {
        self.workouts = workouts
        self.records = records
        self.userExercises = userExercises
        self.library = library
        self.now = now
        self.missingSets = missingSets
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
    /// autres, dont l'historique est alors incomplet : leurs records et leurs marques sont écartés du résultat. Les exercices
    /// dont l'historique arrive encore gardent leurs records et leurs marques.
    private func recompute(only exercises: Set<ExerciseReference>?) async throws -> Int {
        let sessions = if let exercises {
            try await workouts.sessions(containing: exercises, from: .distantPast, to: .distantFuture)
        } else {
            try await workouts.sessions(from: .distantPast, to: .distantFuture)
        }
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let now = now()
        let result = RecordBook.compute(sessions: sessions, loadKind: directory.loadKind(of:), now: now)
        let stored = try await records.records(for: nil).filter { exercises?.contains($0.exercise) ?? true }
        let waiting = try await exercisesAwaitingTheirHistory(stored, pruning: exercises == nil, now: now)
        let touched: (ExerciseReference) -> Bool = { (exercises?.contains($0) ?? true) && !waiting.contains($0) }
        let kept = result.records.filter { touched($0.exercise) } + stored.filter { waiting.contains($0.exercise) }
        if let exercises {
            try await records.replace(with: kept, for: exercises)
        } else {
            try await records.replaceAll(with: kept)
        }
        for session in sessions where session.status == .completed || session.status == .abandoned {
            guard Self.marked(session, with: result.recordSetIDs, touching: touched) != session else { continue }
            // Les marques sont posées sur une copie relue à l'instant : une modification faite pendant le calcul n'est pas écrasée.
            guard let fresh = try await workouts.session(id: session.id) else { continue }
            var marked = Self.marked(fresh, with: result.recordSetIDs, touching: touched)
            guard marked != fresh else { continue }
            marked.updatedAt = now
            try await workouts.save(marked)
        }
        return kept.count
    }

    /// Les exercices dont un record enregistré attend sa série, vue manquante depuis moins de `missingSetGrace`. Le journal
    /// retient la première fois qu'une série est vue manquante ; un recalcul complet (`pruning`) oublie celles qui sont
    /// arrivées ou dont le record est parti. Un record sans série suit la règle commune.
    private func exercisesAwaitingTheirHistory(_ stored: [PersonalRecord], pruning: Bool,
                                               now: Date) async throws -> Set<ExerciseReference> {
        let missing = try await workouts.missingSets(among: Set(stored.compactMap(\.setID)))
        var log = missingSets.firstSeen()
        if pruning { log = log.filter { missing.contains($0.key) } }
        for id in missing where log[id] == nil { log[id] = now }
        if log != missingSets.firstSeen() { missingSets.setFirstSeen(log) }
        return Set(stored.filter { record in
            guard let id = record.setID, missing.contains(id), let since = log[id] else { return false }
            return now.timeIntervalSince(since) < Self.missingSetGrace
        }.map(\.exercise))
    }

    private static func marked(_ session: WorkoutSession, with recordSetIDs: Set<UUID>,
                               touching touched: (ExerciseReference) -> Bool) -> WorkoutSession {
        var marked = session
        for index in marked.sets.indices where touched(marked.sets[index].exercise) {
            marked.sets[index].isPersonalRecord = recordSetIDs.contains(marked.sets[index].id)
        }
        return marked
    }
}
