import Foundation
import PulseDomain

/// Une alternative proposée au remplacement : l'exercice et le remplaçant déjà planifié, avec sa charge proposée.
public struct ReplacementOption: Sendable, Identifiable {
    public let info: ExerciseInfo
    public let exercise: LiveExercise
    public var id: ExerciseReference { info.reference }

    public init(info: ExerciseInfo, exercise: LiveExercise) {
        self.info = info
        self.exercise = exercise
    }
}

extension ActiveSessionService {
    /// Les alternatives à l'exercice `exerciseID` de la séance en cours (spec M4 §19.3), chacune planifiée avec son historique
    /// ou sa charge équivalente. La séance n'est pas changée : `apply(.replaceExercise(…))` fait le remplacement.
    public func replacementOptions(for exerciseID: UUID, reason: ReplacementReason) async throws -> [ReplacementOption] {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard let exercise = session.exercises.first(where: { $0.id == exerciseID }) else { return [] }
            let directory = try await self.directory()
            let profile = try await self.profiles.load()
            let inSession = Set(session.exercises.map(\.exercise))
            let painful = PainRules.activeAreas(await self.pains?.episodesOrNone() ?? [])
            var planned: [(info: ExerciseInfo, exercise: LiveExercise)] = []
            var known: [ExerciseReference: ExerciseSettings?] = [:]
            for info in ReplacementPlanner.alternatives(for: exercise.exercise, directory: directory, profile: profile,
                                                        excluding: inSession, avoiding: painful) {
                let settings = try await self.settings.settings(for: info.reference)
                known[info.reference] = .some(settings)
                if let replacement = try await self.plannedReplacement(
                    of: exercise, with: info.reference, settings: settings, reason: reason, session: session,
                    directory: directory, profile: profile) {
                    planned.append((info, replacement))
                }
            }
            // Chaque remplaçant porte son propre objectif à long terme, figé en une seule lecture de l'historique.
            let frozen = try await self.freezingLongTermGoals(of: planned.map(\.exercise), start: session.startedAt, known: known)
            return zip(planned, frozen).map { ReplacementOption(info: $0.info, exercise: $1) }
        }
    }

    /// Le remplaçant de `exerciseID` par un exercice choisi dans la bibliothèque, ou `nil` s'il ne reste rien à remplacer.
    public func replacement(for exerciseID: UUID, with reference: ExerciseReference,
                            reason: ReplacementReason) async throws -> LiveExercise? {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard let exercise = session.exercises.first(where: { $0.id == exerciseID }) else { return nil }
            let settings = try await self.settings.settings(for: reference)
            guard let replacement = try await self.plannedReplacement(
                of: exercise, with: reference, settings: settings, reason: reason, session: session,
                directory: try await self.directory(), profile: try await self.profiles.load()) else { return nil }
            // Le remplaçant porte son propre objectif à long terme, pas celui de l'exercice remplacé.
            let known: [ExerciseReference: ExerciseSettings?] = [reference: settings]
            return try await self.freezingLongTermGoals(of: [replacement], start: session.startedAt, known: known).first
        }
    }

    // Le remplaçant planifié avec son historique et ses réglages, sans objectif à long terme : l'appelant le fige.
    // swiftlint:disable:next function_parameter_count
    private func plannedReplacement(of exercise: LiveExercise, with reference: ExerciseReference, settings: ExerciseSettings?,
                                    reason: ReplacementReason, session: LiveSession, directory: ExerciseDirectory,
                                    profile: UserProfile?) async throws -> LiveExercise? {
        ReplacementPlanner.replacement(
            of: exercise, with: reference, reason: reason, directory: directory,
            history: try await workouts.lastSets(for: reference, startedBefore: session.proposalHistoryLimit),
            settings: settings, profile: profile, policy: session.policy, loadFactor: session.addedLoadFactor)
    }
}
