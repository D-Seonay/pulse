import Foundation
import PulseDomain

/// What prevents a received program from being saved.
public enum ProgramImportError: Error, Sendable, Equatable {
    /// No profile: the active program is recorded in it.
    case noProfile
}

/// Saves a program received by link (design of 2026-12-26, §7.3): the program as it was read, and the custom exercises of
/// the sender that the user does not already have. Nothing is adapted to the user's equipment or pains.
public struct ProgramImporter: Sendable {
    private let programs: any ProgramRepository
    private let userExercises: any UserExerciseRepository
    private let profiles: any ProfileRepository
    private let now: @Sendable () -> Date
    private let analytics: any AnalyticsTracking

    public init(programs: any ProgramRepository, userExercises: any UserExerciseRepository, profiles: any ProfileRepository,
                now: @escaping @Sendable () -> Date, analytics: any AnalyticsTracking = NoAnalytics()) {
        self.programs = programs
        self.userExercises = userExercises
        self.profiles = profiles
        self.now = now
        self.analytics = analytics
    }

    /// The exercises of the sender that saving `received` would add to the user's. Nothing is written.
    public func newExercises(for received: ReceivedProgram) async throws -> [UserExercise] {
        try await plan(for: received).newExercises
    }

    /// Saves the exercises to add, then the program, then makes it the active program when `activate` is true: the
    /// previous one stays in the user's programs. Without a profile there is nothing to make it active in:
    /// `ProgramImportError.noProfile` is thrown before anything is written.
    ///
    /// When a write fails, what was written before it stays: saving the same `received` again adds nothing twice.
    @discardableResult
    public func save(_ received: ReceivedProgram, activate: Bool) async throws -> Program {
        if activate, try await profiles.load() == nil { throw ProgramImportError.noProfile }
        let plan = try await plan(for: received)
        for exercise in plan.newExercises {
            try await userExercises.save(exercise)
        }
        try await programs.save(plan.program)
        if activate {
            try await makeActive(plan.program.id)
        }
        analytics.track(.programImported(activated: activate))
        return plan.program
    }

    // MARK: - Internal

    /// What a save writes: the program, its rows pointing to the exercises the user keeps, and the exercises to add.
    private struct Plan {
        var program: Program
        var newExercises: [UserExercise]
    }

    /// Each exercise of the sender, in the order of the link, is the user's when one of them that is not archived has the
    /// same name and is counted the same way; otherwise it is added, and the ones after it can be the same as it.
    private func plan(for received: ReceivedProgram) async throws -> Plan {
        var kept = try await userExercises.all(includeArchived: false)
        var newExercises: [UserExercise] = []
        var replacements: [UUID: UUID] = [:]
        for exercise in received.customExercises {
            if let own = kept.first(where: { Self.isSame($0, exercise) }) {
                if own.id != exercise.id { replacements[exercise.id] = own.id }
            } else {
                kept.append(exercise)
                newExercises.append(exercise)
            }
        }
        var program = received.program
        guard !replacements.isEmpty else { return Plan(program: program, newExercises: newExercises) }
        for day in program.days.indices {
            for row in program.days[day].exercises.indices {
                guard case .user(let id) = program.days[day].exercises[row].exercise, let own = replacements[id] else { continue }
                program.days[day].exercises[row].exercise = .user(id: own)
            }
        }
        return Plan(program: program, newExercises: newExercises)
    }

    /// The same name once case and accents are set aside, and the same unit: 30 to 60 seconds must never become 30 to 60
    /// reps.
    private static func isSame(_ own: UserExercise, _ received: UserExercise) -> Bool {
        own.tracksDuration == received.tracksDuration && folded(own.name) == folded(received.name)
    }

    private static func folded(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Only touches the active program of the profile, as adopting a template does: another write to the profile in the
    /// meantime is kept.
    private func makeActive(_ programID: UUID) async throws {
        let now = now()
        let result = try await profiles.update { profile in
            profile.activeProgramID = programID
            profile.updatedAt = now
        }
        if result == nil { throw ProgramImportError.noProfile }
    }
}
