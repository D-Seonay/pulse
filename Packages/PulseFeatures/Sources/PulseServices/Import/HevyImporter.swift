import Foundation
import PulseContent
import PulseDomain

public struct HevyImportResult: Sendable, Equatable {
    public let importedSessions: Int
    public let createdExercises: Int
    /// The number of records after the recompute that closes the import.
    public let records: Int
    /// The new sessions that kept no set: all their exercises ignored, or rows that are all empty.
    public let skippedSessions: Int
    /// The cardio-only sessions of the preview, left aside.
    public let cardioOnlySessions: Int

    public init(importedSessions: Int, createdExercises: Int, records: Int, skippedSessions: Int = 0, cardioOnlySessions: Int = 0) {
        self.importedSessions = importedSessions
        self.createdExercises = createdExercises
        self.records = records
        self.skippedSessions = skippedSessions
        self.cardioOnlySessions = cardioOnlySessions
    }
}

/// Imports the Hevy history (spec M4 §13): reads the export, creates the chosen custom exercises, saves the new sessions,
/// remembers the mapping choices for the next import and recomputes the records. An interrupted import resumes without
/// duplicates: the duplicate rule (`HevyDuplicates`) is rechecked in the database before saving. Imports and deletions
/// go one after the other through the same queue.
public final class HevyImporter: Sendable {
    private let workouts: any WorkoutRepository
    private let userExercises: any UserExerciseRepository
    private let records: RecordsService
    private let mappings: any HevyMappingStore
    private let library: ContentLibrary
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    /// Anonymous usage statistics: an import finished, with the number of sessions as a bucket (docs/analytics.md).
    private let analytics: any AnalyticsTracking
    private let queue = SerialTaskQueue()

    public init(workouts: any WorkoutRepository, userExercises: any UserExerciseRepository, records: RecordsService,
                mappings: any HevyMappingStore, library: ContentLibrary, calendar: Calendar, now: @escaping @Sendable () -> Date,
                analytics: any AnalyticsTracking = NoAnalytics()) {
        self.workouts = workouts
        self.userExercises = userExercises
        self.records = records
        self.mappings = mappings
        self.library = library
        self.calendar = calendar
        self.now = now
        self.analytics = analytics
    }

    /// What importing `data` would do, given the sessions already in the database, the custom exercises and the choices kept.
    public func preview(_ data: Data) async throws -> HevyImportPreview {
        let rows = try HevyCSV.rows(from: data, calendar: calendar)
        let existing = try await workouts.sessions(from: .distantPast, to: .distantFuture)
        return try HevyImportPlanner.preview(rows: rows, existing: existing, library: library,
                                             userExercises: try await userExercises.all(includeArchived: true),
                                             remembered: mappings.load())
    }

    /// Imports the new sessions of `preview`, in order. Only the names in the preview count; a name missing from `choices`
    /// is not imported. `progress` receives the share of sessions processed, after each one.
    public func run(_ preview: HevyImportPreview, choices: [String: HevyMappingChoice],
                    progress: @escaping @Sendable (Double) -> Void) async throws -> HevyImportResult {
        let result = try await queue.run { try await self.importing(preview, choices: choices, progress: progress) }
        analytics.track(.hevyImportCompleted(sessions: result.importedSessions))
        return result
    }

    /// Deletes all the sessions imported from Hevy then recomputes the records. Returns the number of sessions deleted.
    public func removeImportedSessions() async throws -> Int {
        try await queue.run {
            let imported = try await self.workouts.sessions(from: .distantPast, to: .distantFuture).filter { $0.source == .hevy }
            for session in imported {
                try await self.workouts.delete(id: session.id)
            }
            _ = try await self.records.recomputeAll()
            return imported.count
        }
    }

    // MARK: - Internal

    private func importing(_ preview: HevyImportPreview, choices: [String: HevyMappingChoice],
                           progress: @Sendable (Double) -> Void) async throws -> HevyImportResult {
        let now = now()
        let resolution = try await resolve(preview, choices: choices, now: now)
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let references = resolution.choices.compactMapValues(\.reference)
        var (imported, skipped) = (0, 0)
        let saved = try await savedSince(preview)
        var written: Set<String> = []
        for (index, workout) in preview.newWorkouts.enumerated() {
            if !saved[index], written.insert(HevyDuplicates.sameMinuteKey(of: workout)).inserted {
                if let session = HevySessionBuilder.session(from: workout, references: references, directory: directory, now: now) {
                    try await workouts.save(session)
                    imported += 1
                } else {
                    skipped += 1
                }
            }
            progress(Double(index + 1) / Double(preview.newWorkouts.count))
        }
        return HevyImportResult(importedSessions: imported, createdExercises: resolution.created,
                                records: try await records.recomputeAll(), skippedSessions: skipped,
                                cardioOnlySessions: preview.cardioOnlyWorkoutCount)
    }

    /// Creates a custom exercise for each `.create` and returns the choices for the preview names, the creations now `.user`.
    /// An exercise already there is reused rather than recreated (preview run again, resume after an error). Each creation is
    /// remembered at once, so that a resume does not recreate the exercise; then all the choices are.
    private func resolve(_ preview: HevyImportPreview, choices: [String: HevyMappingChoice],
                         now: Date) async throws -> (choices: [String: HevyMappingChoice], created: Int) {
        var remembered = mappings.load()
        var existing = try await userExercises.all(includeArchived: true)
        var resolved: [String: HevyMappingChoice] = [:]
        var created = 0
        for summary in preview.names {
            guard var choice = choices[summary.name] else { continue }
            if case .create(let draft) = choice {
                if let id = Self.existingExercise(for: summary.name, draft: draft, remembered: remembered, in: existing) {
                    choice = .user(id: id)
                } else {
                    let exercise = draft.userExercise(id: UUID(), now: now)
                    try await userExercises.save(exercise)
                    existing.append(exercise)
                    choice = .user(id: exercise.id)
                    created += 1
                }
                remembered[summary.name] = choice
                mappings.save(remembered)
            }
            resolved[summary.name] = choice
        }
        mappings.save(remembered.merging(resolved) { _, chosen in chosen })
        return (resolved, created)
    }

    /// The custom exercise that already stands for the creation: the one remembered for the name if it still exists, otherwise
    /// a non-archived exercise whose folded name is the draft's (the preview's rule).
    private static func existingExercise(for name: String, draft: UserExerciseDraft, remembered: [String: HevyMappingChoice],
                                         in exercises: [UserExercise]) -> UUID? {
        if case .user(let id) = remembered[name], exercises.contains(where: { $0.id == id }) { return id }
        let folded = SearchText.fold(draft.name)
        return exercises.first { !$0.isArchived && SearchText.fold($0.name) == folded }?.id
    }

    /// For each new session of the preview, true if it has reached the database since: import resumed after an interruption,
    /// preview run again, or the same file imported meanwhile by another device, from another time zone. The sessions the
    /// preview had already recognized do not count a second time.
    private func savedSince(_ preview: HevyImportPreview) async throws -> [Bool] {
        let starts = preview.newWorkouts.map(\.startedAt)
        guard let first = starts.min(), let last = starts.max() else { return [] }
        let existing = try await workouts.sessions(from: first.addingTimeInterval(-HevyDuplicates.maxShift - 60),
                                                   to: last.addingTimeInterval(HevyDuplicates.maxShift + 60))
        return HevyDuplicates.matches(preview.newWorkouts, in: existing, claimed: preview.matchedSessionIDs).map { $0 != nil }
    }
}

private extension HevyMappingChoice {
    /// The Pulse exercise designated; `nil` for an ignored name or an exercise not yet created.
    var reference: ExerciseReference? {
        switch self {
        case .content(let id): .content(id: id)
        case .user(let id): .user(id: id)
        case .create, .ignore: nil
        }
    }
}
