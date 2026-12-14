import Foundation

public protocol WorkoutRepository: Sendable {
    /// Séances dont `startedAt` est dans `[from, to)`, triées par date croissante.
    func sessions(from: Date, to: Date) async throws -> [WorkoutSession]
    /// Les mêmes séances, dans le même ordre, sans leurs séries (`sets` vide) : pour qui ne lit que l'en-tête (date, genre,
    /// statut, durée, RPE, distance). Le magasin SwiftData ne charge alors aucune série.
    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession]
    /// Les séances de `[from, to)` qui ont au moins une série d'un des `exercises`, entières (avec toutes leurs séries, celles
    /// des autres exercices comprises) et dans l'ordre de `sessions(from:to:)` : exactement ce que rendrait cette lecture une
    /// fois filtrée. Les records, les plateaus et le récap d'un exercice ne lisent que ses séances (#214).
    func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession]
    func session(id: UUID) async throws -> WorkoutSession?
    /// Enregistre la séance et ses séries.
    func save(_ session: WorkoutSession) async throws
    func delete(id: UUID) async throws
    /// Séries hors échauffement (travail, dégressives, échec) de la dernière séance terminée ou abandonnée, non supprimée,
    /// contenant l'exercice et commencée avant `date`, triées par ordre. Une séance en cours n'est pas « la dernière fois ».
    /// Une séance saisie après coup (spec M4 §19.4) lit ainsi l'historique antérieur à son début. Une séance faite en décharge
    /// appliquée (`WorkoutSession.isDeloaded`) n'est jamais « la dernière fois » : les charges proposées repartent de la séance
    /// d'avant la décharge.
    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet]
    /// Les `limit` dernières séances terminées ou abandonnées, non supprimées, contenant l'exercice hors échauffement et
    /// commencées avant `date`, de la plus récente à la plus ancienne, décharges comprises (marquées) : la pause depuis la
    /// dernière fois, les échecs répétés et la note à reprendre.
    func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession]
    /// Le nombre de séances Pulse (`source == .pulse`) de ce genre, terminées et non supprimées : la demande de note.
    func completedPulseSessionCount(kind: SessionKind) async throws -> Int
    /// Le début de la plus ancienne séance non supprimée qui ne vient pas d'Apple Santé, ou `nil` sans aucune : le début de
    /// l'historique d'entraînement, que l'accueil lit à chaque passage.
    func oldestRecordedStart() async throws -> Date?
    /// Le même début, lu sur les seules séances commencées avant `date` et sans la séance `excluded` : le récap d'une séance
    /// passée ne voit que ce qui la précède, et une séance déjà écrite ne compte pas pour elle-même.
    func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date?
    /// Parmi ces séries, celles qui ne sont pas encore arrivées d'iCloud : le magasin n'en a aucune trace, ni active ni
    /// supprimée, ou les a sans leur séance. Sur un nouvel appareil, le premier import apporte l'historique par morceaux : le
    /// recalcul des records ne retire pas un record dont la série manque encore (#275).
    func missingSets(among ids: Set<UUID>) async throws -> Set<UUID>
}

extension WorkoutRepository {
    /// Par défaut, lit les séances entières puis retire leurs séries ; le magasin SwiftData ne les charge pas.
    public func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        try await sessions(from: from, to: to).map(\.header)
    }

    /// Par défaut, lit toutes les séances ; le magasin SwiftData ne lit que la plus ancienne.
    public func oldestRecordedStart() async throws -> Date? {
        try await sessions(from: .distantPast, to: .distantFuture).lazy.filter { $0.source != .appleHealth }.map(\.startedAt).min()
    }

    /// Par défaut, lit les en-têtes d'avant `date` ; le magasin SwiftData ne lit que les deux plus anciennes.
    public func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        try await sessionHeaders(from: .distantPast, to: date).lazy
            .filter { $0.source != .appleHealth && $0.id != excluded }.map(\.startedAt).min()
    }

    /// Par défaut, lit les séances entières puis les filtre ; le magasin SwiftData part des séries de ces exercices.
    public func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        try await sessions(from: from, to: to).filter { session in session.sets.contains { exercises.contains($0.exercise) } }
    }

    /// Par défaut, aucune : un dépôt sans synchronisation n'a jamais d'historique partiel.
    public func missingSets(among ids: Set<UUID>) async throws -> Set<UUID> {
        []
    }

    /// Par défaut, compte les séances lues ; le magasin SwiftData compte sans les charger.
    public func completedPulseSessionCount(kind: SessionKind) async throws -> Int {
        try await sessions(from: .distantPast, to: .distantFuture)
            .filter { $0.status == .completed && $0.source == .pulse && $0.kind == kind }.count
    }

    /// Par défaut, lit toutes les séances d'avant `date` ; le magasin SwiftData ne lit que les séries de l'exercice.
    public func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession] {
        let finished = try await sessions(from: .distantPast, to: date).filter { $0.status != .inProgress }
        let ordered = finished.sorted { ($0.startedAt, $0.createdAt) > ($1.startedAt, $1.createdAt) }
        return Array(ordered.lazy.compactMap { RecentExerciseSession($0, exercise: exercise) }.prefix(max(0, limit)))
    }

    /// Les séries de la dernière fois, quelle que soit sa date.
    public func lastSets(for exercise: ExerciseReference) async throws -> [WorkoutSet] {
        try await lastSets(for: exercise, startedBefore: .distantFuture)
    }
}
