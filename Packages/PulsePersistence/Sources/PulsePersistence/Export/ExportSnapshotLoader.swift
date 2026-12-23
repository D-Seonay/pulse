import Foundation
import PulseDomain
import SwiftData

/// All the exportable data, read at once.
public struct ExportSnapshot: Sendable {
    public var profile: UserProfile?
    public var programs: [Program] = []
    public var userExercises: [UserExercise] = []
    public var exerciseSettings: [ExerciseSettings] = []
    public var workoutSessions: [WorkoutSession] = []
    public var runTracks: [RunTrack] = []
    public var sessionPhotos: [SessionPhoto] = []
    public var scheduledDays: [ScheduledDay] = []
    public var dailyRecoveries: [DailyRecovery] = []
    /// The civil day key of each score, by identifier: the nights attach to it (`NightTimesJoin`). Not exported.
    var dailyRecoveryKeys: [UUID: String] = [:]
    public var checkIns: [CheckIn] = []
    public var journalEntries: [JournalEntry] = []
    public var painEpisodes: [PainEpisode] = []
    public var supplements: [Supplement] = []
    public var supplementIntakes: [SupplementIntake] = []
    public var bodyMeasurements: [BodyMeasurement] = []
    public var personalRecords: [PersonalRecord] = []

    public init() {}

    /// Content identifiers referenced by the routines, sets and records.
    public var referencedContentExerciseIDs: Set<String> {
        var ids = Set<String>()
        for program in programs { ids.formUnion(program.days.flatMap(\.exercises).compactMap(\.exercise.contentID)) }
        for session in workoutSessions { ids.formUnion(session.sets.compactMap(\.exercise.contentID)) }
        ids.formUnion(exerciseSettings.compactMap(\.exercise.contentID))
        ids.formUnion(personalRecords.compactMap(\.exercise.contentID))
        return ids
    }
}

/// Reads the non-deleted records, sorted like the repositories.
@ModelActor
public actor ExportSnapshotLoader {
    public func snapshot() throws -> ExportSnapshot {
        var snapshot = ExportSnapshot()
        snapshot.profile = try fetch(StoredProfile.self, #Predicate { $0.deletedAt == nil }, [SortDescriptor(\.createdAt)])
            .first?.toDomain()
        snapshot.programs = try fetch(StoredProgram.self, #Predicate { $0.deletedAt == nil },
                                      [SortDescriptor(\.createdAt), SortDescriptor(\.name)]).map { $0.toDomain() }
        snapshot.userExercises = try fetch(StoredUserExercise.self, #Predicate { $0.deletedAt == nil },
                                           [SortDescriptor(\.name), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        // One setting per exercise, the most recent, as the app reads it (#291): an iCloud duplicate does not export two
        // contradictory favorites.
        snapshot.exerciseSettings = Self.latestRows(try fetch(StoredExerciseSettings.self, #Predicate { $0.deletedAt == nil },
                                                              [SortDescriptor(\.createdAt), SortDescriptor(\.id)]).map { $0.toDomain() })
        // The Pulse sessions (synced store) and the sessions imported from Apple Health (local store), merged;
        // Pulse runs get their heart rate and estimated RPE back from the local summary.
        let syncedRows = try fetch(StoredWorkoutSession.self, #Predicate { $0.deletedAt == nil },
                                   [SortDescriptor(\.startedAt), SortDescriptor(\.createdAt)])
        let synced = try RunHealthSummaryJoin.fill(syncedRows.map { $0.toDomain() }, in: modelContext)
        let imported = try fetch(StoredImportedWorkout.self, #Predicate { $0.deletedAt == nil },
                                 [SortDescriptor(\.startedAt), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        snapshot.workoutSessions = (synced + imported).sorted { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }
        snapshot.runTracks = try runTracks()
        // A photo without a session (incomplete CloudKit row) is not exported: `toDomain` would invent an identifier there. A photo
        // whose session does not exist (abandoned or deleted session) appears nowhere (spec §5.1): not in the JSON, CSV or photos/.
        let liveSessionIDs = Set(snapshot.workoutSessions.map(\.id))
        snapshot.sessionPhotos = try fetch(StoredSessionPhoto.self, #Predicate { $0.deletedAt == nil && $0.sessionID != nil },
                                           [SortDescriptor(\.createdAt), SortDescriptor(\.order), SortDescriptor(\.id)])
            .map { $0.toDomain() }
            .filter { liveSessionIDs.contains($0.sessionID) }
        let calendar = Calendar.current
        // One row per program and civil day, the authoritative one, at midnight of its day (#291), as the app reads it.
        snapshot.scheduledDays = ScheduledDayRows.byDay(try fetch(StoredScheduledDay.self, #Predicate { $0.deletedAt == nil }, []),
                                                        calendar: calendar)
            .compactMap { key, rows in rows.first?.toDomain(key: key, calendar: calendar) }
            .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
        // One score and one check-in per civil day, the most recent, as the app reads them; the raw Apple Health values come
        // from the local store, glued back onto each score.
        let recoveries = DayRows.latest(try fetch(StoredDailyRecovery.self, #Predicate { $0.deletedAt == nil }, []), calendar: calendar)
            .map { (key: $0.key, recovery: $0.row.toDomain()) }
        let readings = try fetch(StoredRecoveryReading.self, #Predicate { _ in true }, [SortDescriptor(\.day)])
        snapshot.dailyRecoveries = RecoveryReadingJoin.fill(recoveries, with: readings, calendar: calendar)
        snapshot.dailyRecoveryKeys = Dictionary(recoveries.map { ($0.recovery.id, $0.key) }, uniquingKeysWith: { first, _ in first })
        snapshot.checkIns = DayRows.latest(try fetch(StoredCheckIn.self, #Predicate { $0.deletedAt == nil }, []), calendar: calendar)
            .map { $0.row.toDomain() }
        snapshot.journalEntries = DayRows.latest(try fetch(StoredJournalEntry.self, #Predicate { $0.deletedAt == nil }, []),
                                                 calendar: calendar).map { $0.row.toDomain() }
        snapshot.painEpisodes = try fetch(StoredPainEpisode.self, #Predicate { $0.deletedAt == nil },
                                          [SortDescriptor(\.startedAt), SortDescriptor(\.createdAt)]).compactMap { $0.toDomain() }
        snapshot.supplements = try fetch(StoredSupplement.self, #Predicate { $0.deletedAt == nil },
                                         [SortDescriptor(\.order), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        snapshot.supplementIntakes = try fetch(StoredSupplementIntake.self, #Predicate { $0.deletedAt == nil },
                                               [SortDescriptor(\.takenAt), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        let manual = try fetch(StoredBodyMeasurement.self, #Predicate { $0.deletedAt == nil },
                               [SortDescriptor(\.date), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        let healthMeasures = try fetch(StoredImportedBodyMeasurement.self, #Predicate { $0.deletedAt == nil },
                                       [SortDescriptor(\.date), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        snapshot.bodyMeasurements = (manual + healthMeasures).sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        snapshot.personalRecords = try fetch(StoredPersonalRecord.self, #Predicate { $0.deletedAt == nil },
                                             [SortDescriptor(\.date, order: .reverse)]).map { $0.toDomain() }
        return snapshot
    }

    /// One track per session: if two devices each created one (no unique key on the CloudKit side), the most recent.
    private func runTracks() throws -> [RunTrack] {
        let rows = try fetch(StoredRunTrack.self, #Predicate { $0.deletedAt == nil }, [SortDescriptor(\.updatedAt, order: .reverse)])
        var seen = Set<UUID>()
        return rows.filter { seen.insert($0.id).inserted }.map { $0.toDomain() }
            .sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id.uuidString < $1.id.uuidString }
    }

    /// The image bytes of a live photo, read one by one so that all the photos are never held in memory.
    /// Nil if the photo is deleted or if its image has not yet come down from iCloud. The temporary objects of the read
    /// are released right away (`autoreleasepool`): only the copy of the bytes comes out.
    public func imageData(ofPhoto photoID: UUID) throws -> Data? {
        var descriptor = FetchDescriptor<StoredSessionPhoto>(predicate: #Predicate { $0.id == photoID && $0.deletedAt == nil },
                                                             sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try autoreleasepool {
            try modelContext.fetch(descriptor).first?.imageData
        }
    }

    private func fetch<T: PersistentModel>(_ type: T.Type, _ predicate: Predicate<T>, _ sort: [SortDescriptor<T>]) throws -> [T] {
        try modelContext.fetch(FetchDescriptor<T>(predicate: predicate, sortBy: sort))
    }

    /// The rows kept by `latestByExercise`, in reading order.
    private static func latestRows(_ settings: [ExerciseSettings]) -> [ExerciseSettings] {
        let kept = Set(settings.latestByExercise.values.map(\.id))
        return settings.filter { kept.contains($0.id) }
    }
}
