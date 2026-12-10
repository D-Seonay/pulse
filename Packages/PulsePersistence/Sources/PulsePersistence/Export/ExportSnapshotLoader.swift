import Foundation
import PulseDomain
import SwiftData

/// Toutes les données exportables, lues en une fois.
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
    /// La clé de jour civile de chaque score, par identifiant : les nuits s'y rattachent (`NightTimesJoin`). Pas exportée.
    var dailyRecoveryKeys: [UUID: String] = [:]
    public var checkIns: [CheckIn] = []
    public var journalEntries: [JournalEntry] = []
    public var painEpisodes: [PainEpisode] = []
    public var supplements: [Supplement] = []
    public var supplementIntakes: [SupplementIntake] = []
    public var bodyMeasurements: [BodyMeasurement] = []
    public var personalRecords: [PersonalRecord] = []

    public init() {}

    /// Identifiants de contenu référencés par les routines, les séries et les records.
    public var referencedContentExerciseIDs: Set<String> {
        var ids = Set<String>()
        for program in programs { ids.formUnion(program.days.flatMap(\.exercises).compactMap(\.exercise.contentID)) }
        for session in workoutSessions { ids.formUnion(session.sets.compactMap(\.exercise.contentID)) }
        ids.formUnion(exerciseSettings.compactMap(\.exercise.contentID))
        ids.formUnion(personalRecords.compactMap(\.exercise.contentID))
        return ids
    }
}

/// Lit les enregistrements non supprimés, triés comme les dépôts.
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
        // Un réglage par exercice, le plus récent, comme l'app le lit (#291) : un doublon iCloud n'exporte pas deux favoris
        // contradictoires.
        snapshot.exerciseSettings = Self.latestPerExercise(try fetch(StoredExerciseSettings.self, #Predicate { $0.deletedAt == nil },
                                                                     [SortDescriptor(\.createdAt), SortDescriptor(\.id)])
                                                               .map { $0.toDomain() })
        // Les séances Pulse (magasin synchronisé) et les séances importées d'Apple Health (magasin local), fusionnées ;
        // les courses Pulse retrouvent leur FC et leur RPE estimé dans le résumé local.
        let syncedRows = try fetch(StoredWorkoutSession.self, #Predicate { $0.deletedAt == nil },
                                   [SortDescriptor(\.startedAt), SortDescriptor(\.createdAt)])
        let synced = try RunHealthSummaryJoin.fill(syncedRows.map { $0.toDomain() }, in: modelContext)
        let imported = try fetch(StoredImportedWorkout.self, #Predicate { $0.deletedAt == nil },
                                 [SortDescriptor(\.startedAt), SortDescriptor(\.createdAt)]).map { $0.toDomain() }
        snapshot.workoutSessions = (synced + imported).sorted { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }
        snapshot.runTracks = try runTracks()
        // Une photo sans séance (ligne CloudKit incomplète) n'est pas exportée : `toDomain` y inventerait un identifiant. Une photo
        // dont la séance n'existe pas (séance abandonnée ou supprimée) n'apparaît nulle part (spec §5.1) : ni JSON, ni CSV, ni photos/.
        let liveSessionIDs = Set(snapshot.workoutSessions.map(\.id))
        snapshot.sessionPhotos = try fetch(StoredSessionPhoto.self, #Predicate { $0.deletedAt == nil && $0.sessionID != nil },
                                           [SortDescriptor(\.createdAt), SortDescriptor(\.order), SortDescriptor(\.id)])
            .map { $0.toDomain() }
            .filter { liveSessionIDs.contains($0.sessionID) }
        let calendar = Calendar.current
        // Une ligne par programme et par jour civil, celle qui fait foi, à minuit de son jour (#291), comme l'app la lit.
        snapshot.scheduledDays = ScheduledDayRows.byDay(try fetch(StoredScheduledDay.self, #Predicate { $0.deletedAt == nil }, []),
                                                        calendar: calendar)
            .compactMap { key, rows in rows.first?.toDomain(key: key, calendar: calendar) }
            .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
        // Un score et un check-in par jour civil, le plus récent, comme l'app les lit ; les valeurs brutes d'Apple Health viennent
        // du magasin local, recollées sur chaque score.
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

    /// Un tracé par séance : si deux appareils en ont créé chacun un (pas de clé unique côté CloudKit), le plus récent.
    private func runTracks() throws -> [RunTrack] {
        let rows = try fetch(StoredRunTrack.self, #Predicate { $0.deletedAt == nil }, [SortDescriptor(\.updatedAt, order: .reverse)])
        var seen = Set<UUID>()
        return rows.filter { seen.insert($0.id).inserted }.map { $0.toDomain() }
            .sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id.uuidString < $1.id.uuidString }
    }

    /// Les octets de l'image d'une photo vivante, lus un par un pour ne jamais tenir toutes les photos en mémoire.
    /// Nil si la photo est supprimée ou si son image n'est pas encore descendue d'iCloud. Les objets temporaires de la lecture
    /// sont rendus aussitôt (`autoreleasepool`) : seule la copie des octets sort.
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

    /// Le réglage le plus récent de chaque exercice (`updatedAt`, puis l'identifiant), dans l'ordre de lecture.
    static func latestPerExercise(_ settings: [ExerciseSettings]) -> [ExerciseSettings] {
        var latest: [ExerciseReference: ExerciseSettings] = [:]
        for item in settings {
            if let kept = latest[item.exercise], (kept.updatedAt, kept.id.uuidString) >= (item.updatedAt, item.id.uuidString) {
                continue
            }
            latest[item.exercise] = item
        }
        let keptIDs = Set(latest.values.map(\.id))
        return settings.filter { keptIDs.contains($0.id) }
    }
}
