import Foundation
import PulseDomain

/// An alternative offered for the replacement: the exercise and the already planned replacement, with its proposed load.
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
    /// The alternatives to the exercise `exerciseID` of the session in progress (spec M4 §19.3), each planned with its history
    /// or its equivalent load. The session is not changed: `apply(.replaceExercise(…))` does the replacement.
    public func replacementOptions(for exerciseID: UUID, reason: ReplacementReason) async throws -> [ReplacementOption] {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard let exercise = session.exercises.first(where: { $0.id == exerciseID }) else { return [] }
            let directory = try await self.directory()
            let profile = try await self.profiles.load()
            let painful = PainRules.activeAreas(await self.pains?.episodesOrNone() ?? [])
            var planned: [(info: ExerciseInfo, exercise: LiveExercise)] = []
            var known: [ExerciseReference: ExerciseSettings?] = [:]
            for info in ReplacementPlanner.alternatives(for: exercise.exercise, directory: directory, profile: profile,
                                                        excluding: session.usedExercises, avoiding: painful) {
                let settings = try await self.settings.settings(for: info.reference)
                known[info.reference] = .some(settings)
                if let replacement = try await self.plannedReplacement(
                    of: exercise, with: info.reference, settings: settings, reason: reason, session: session,
                    directory: directory, profile: profile) {
                    planned.append((info, replacement))
                }
            }
            // Each replacement carries its own long-term target, frozen in a single read of the history.
            let frozen = try await self.freezingLongTermGoals(of: planned.map(\.exercise), start: session.startedAt, known: known)
            return zip(planned, frozen).map { ReplacementOption(info: $0.info, exercise: $1) }
        }
    }

    /// The replacement of `exerciseID` by an exercise chosen from the library, or `nil` if there is nothing left to replace.
    public func replacement(for exerciseID: UUID, with reference: ExerciseReference,
                            reason: ReplacementReason) async throws -> LiveExercise? {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard let exercise = session.exercises.first(where: { $0.id == exerciseID }) else { return nil }
            let settings = try await self.settings.settings(for: reference)
            guard let replacement = try await self.plannedReplacement(
                of: exercise, with: reference, settings: settings, reason: reason, session: session,
                directory: try await self.directory(), profile: try await self.profiles.load()) else { return nil }
            // The replacement carries its own long-term target, not that of the replaced exercise.
            let known: [ExerciseReference: ExerciseSettings?] = [reference: settings]
            return try await self.freezingLongTermGoals(of: [replacement], start: session.startedAt, known: known).first
        }
    }

    // The replacement planned with its history and its settings, without a long-term target: the caller freezes it.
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
