import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

@Test func v1StoreOpensAsV3KeepingData() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let knownID = UUID()
    try writeV1Store(in: directory, profileID: knownID)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profile = try await SwiftDataProfileRepository(modelContainer: container).load()
    #expect(profile?.id == knownID)
    #expect(profile?.firstName == nil)
    let recoveries = try await SwiftDataRecoveryRepository(modelContainer: container, calendar: Fixed.calendar)
        .dailyRecoveries(from: .distantPast, to: .distantFuture)
    #expect(recoveries.map(\.score) == [58])
    #expect(recoveries.first?.originalSessionChosen == nil)
}

@Test func v2StoreWithProgramAndSessionsOpensAsV3() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeV2Store(in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let program = try #require(try await SwiftDataProgramRepository(modelContainer: container).programs(includeArchived: false).first)
    #expect(program.days.map(\.name) == ["Jour 1", "Jour 2"])
    #expect(program.days[0].exercises.map(\.order) == [0, 1, 2])
    #expect(program.days[0].exercises[1].supersetGroup == 1)
    #expect(program.days[0].exercises.allSatisfy { $0.setTargets == nil })
    let sessions = try await SwiftDataWorkoutRepository(modelContainer: container).sessions(from: .distantPast, to: .distantFuture)
    let session = try #require(sessions.first)
    #expect(session.sets.count == 9)
    #expect(session.exerciseNotes.isEmpty)
    #expect(session.sets.allSatisfy { $0.durationSeconds == nil })
    let user = try #require(try await SwiftDataUserExerciseRepository(modelContainer: container).all(includeArchived: false).first)
    #expect(user.loadKind == .external && user.isCompound == false && user.tracksDuration == false)
}

@Test func v3StoreOpensAsV4KeepingData() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeV3Store(in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let context = ModelContext(container)
    let recoveries = try context.fetch(FetchDescriptor<StoredDailyRecovery>())
    #expect(recoveries.count == 1)
    #expect(recoveries.first?.sdnnMs == 50)
    let sessions = try context.fetch(FetchDescriptor<StoredWorkoutSession>())
    #expect(sessions.count == 1)
    #expect(sessions.first?.source == SessionSource.appleHealth.rawValue)
    #expect(try context.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 0)
}

@Test func v4StoreOpensAsV5KeepingData() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let pulseID = try writeV4Store(in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let workouts = SwiftDataWorkoutRepository(modelContainer: container)
    let sessions = try await workouts.sessions(from: .distantPast, to: .distantFuture)
    #expect(sessions.map(\.source) == [.pulse, .appleHealth])
    #expect(sessions.first?.id == pulseID && sessions.last?.averageHeartRate == 151)
    let context = ModelContext(container)
    #expect(try context.fetchCount(FetchDescriptor<StoredRunTrack>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<StoredRunDraft>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<StoredRunHealthSummary>()) == 0)
    let tracks = SwiftDataRunTrackRepository(modelContainer: container)
    try await tracks.save(Sample.runTrack(sessionID: pulseID))
    #expect(try await tracks.track(for: pulseID)?.points.count == 4)
}

@Test func v5StoreOpensAsV6KeepingData() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let pulseID = try writeV5Store(in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let workouts = SwiftDataWorkoutRepository(modelContainer: container)
    let sessions = try await workouts.sessions(from: .distantPast, to: .distantFuture)
    #expect(sessions.map(\.id) == [pulseID])
    let tracks = SwiftDataRunTrackRepository(modelContainer: container)
    #expect(try await tracks.track(for: pulseID)?.points.count == 4)
    #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredSessionPhoto>()) == 0)
    let photos = SwiftDataSessionPhotoRepository(modelContainer: container)
    let photo = Sample.sessionPhoto(sessionID: pulseID, order: 0)
    try await photos.add(photo, image: Sample.photoImage(seed: 7))
    #expect(try await photos.photos(for: pulseID).map(\.id) == [photo.id])
    #expect(try await photos.image(of: photo.id) == Sample.photoImage(seed: 7))
}

@Test func v7StoreOpensAsV8KeepingProfile() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let knownID = UUID()
    try writeV7Store(in: directory, profileID: knownID)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profile = try #require(try await SwiftDataProfileRepository(modelContainer: container).load())
    #expect(profile.id == knownID && profile.firstName == "Mathéo")
    #expect(profile.sleepGoalMinutes == nil && profile.weekdayWakeMinutes == nil && profile.weekendWakeMinutes == nil)
    #expect(profile.bedtimeReminderEnabled == false && profile.bedtimeReminderLeadMinutes == nil)
}

/// A V8 store with two scores and two check-ins for the same day (two devices), a local reading of that day and another
/// written at midnight of another time zone, and a run draft in the old format: on opening in V9, a single live score and a single
/// check-in, the most recent, all with their key; the reading from here gets its key, the one from the other time zone, whose day
/// is only estimated, stays without a key; the draft can be read again.
@Test func v8StoreWithDuplicateDaysOpensAsV9WithOneRowPerDay() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let draft = try writeV8Store(in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let context = ModelContext(container)
    let recoveries = try context.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(recoveries.map(\.score) == [70])
    #expect(try context.fetchCount(FetchDescriptor<StoredDailyRecovery>()) == 2)
    let checkIns = try context.fetch(FetchDescriptor<StoredCheckIn>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(checkIns.map(\.score) == [80])
    #expect((recoveries.map(\.dayKey) + checkIns.map(\.dayKey)).allSatisfy { $0 != nil })
    let readings = try context.fetch(FetchDescriptor<StoredRecoveryReading>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
    #expect(readings.map(\.sdnnMs) == [55, 45])
    #expect(readings.map { $0.dayKey != nil } == [true, false])
    #expect(try await SwiftDataRunDraftStore(modelContainer: container).load() == draft)
}

private func makeStoreDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// The V2 synced models, with the frozen copies of the six models changed in V3, the profile changed in V8 and the score
/// and check-in changed in V9.
private let v2SyncedModels: [any PersistentModel.Type] = [
    PulseSchemaV7.StoredProfile.self, PulseSchemaV2.StoredProgram.self, PulseSchemaV2.StoredRoutineDay.self,
    PulseSchemaV2.StoredRoutineExercise.self, PulseSchemaV2.StoredUserExercise.self, PulseSchemaV2.StoredWorkoutSession.self,
    PulseSchemaV2.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self, PulseSchemaV8.StoredDailyRecovery.self,
    PulseSchemaV8.StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self,
    StoredPersonalRecord.self
]

/// The local models from before V4.
private let v3LocalModels: [any PersistentModel.Type] = [
    StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self
]

/// Opens a container with no migration plan on `synced.store` and `local.store` of `directory`, for a frozen version.
private func makeFrozenContainer(_ version: any VersionedSchema.Type, synced: [any PersistentModel.Type],
                                 local: [any PersistentModel.Type] = v3LocalModels, in directory: URL) throws -> ModelContainer {
    let configurations = [
        ModelConfiguration("synced", schema: Schema(synced), url: directory.appending(path: "synced.store"),
                           cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(local), url: directory.appending(path: "local.store"),
                           cloudKitDatabase: .none)
    ]
    return try ModelContainer(for: Schema(versionedSchema: version), configurations: configurations)
}

/// Writes a store on disk with the V1 schema, then releases the container on exit.
private func writeV1Store(in directory: URL, profileID: UUID) throws {
    let synced: [any PersistentModel.Type] = [
        PulseSchemaV1.StoredProfile.self, PulseSchemaV2.StoredProgram.self, PulseSchemaV2.StoredRoutineDay.self,
        PulseSchemaV2.StoredRoutineExercise.self, PulseSchemaV2.StoredUserExercise.self, PulseSchemaV2.StoredWorkoutSession.self,
        PulseSchemaV2.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self, PulseSchemaV1.StoredDailyRecovery.self,
        PulseSchemaV8.StoredCheckIn.self,
        PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self
    ]
    let container = try makeFrozenContainer(PulseSchemaV1.self, synced: synced, in: directory)
    let context = ModelContext(container)
    let profile = PulseSchemaV1.StoredProfile()
    profile.id = profileID
    profile.createdAt = Fixed.t0
    context.insert(profile)
    let recovery = PulseSchemaV1.StoredDailyRecovery()
    recovery.day = Fixed.calendar.startOfDay(for: Fixed.t0)
    recovery.score = 58
    context.insert(recovery)
    try context.save()
}

/// Writes a V2 store: a program of 2 days × 3 exercises (one of them a superset), a session of 9 sets, a custom exercise.
private func writeV2Store(in directory: URL) throws {
    let container = try makeFrozenContainer(PulseSchemaV2.self, synced: v2SyncedModels, in: directory)
    let context = ModelContext(container)
    let program = PulseSchemaV2.StoredProgram()
    program.name = "Programme"
    program.sessionsPerWeek = 2
    context.insert(program)
    for dayIndex in 0..<2 {
        let day = PulseSchemaV2.StoredRoutineDay()
        day.order = dayIndex
        day.name = "Jour \(dayIndex + 1)"
        day.program = program
        context.insert(day)
        for order in 0..<3 {
            let exercise = PulseSchemaV2.StoredRoutineExercise()
            exercise.order = order
            exercise.contentExerciseID = "bench-press-barbell"
            exercise.supersetGroup = order == 0 ? nil : 1
            exercise.day = day
            context.insert(exercise)
        }
    }
    insertV2Session(in: context)
    let user = PulseSchemaV2.StoredUserExercise()
    user.name = "Rowing machine du coin"
    context.insert(user)
    try context.save()
}

private func insertV2Session(in context: ModelContext) {
    let session = PulseSchemaV2.StoredWorkoutSession()
    session.startedAt = Fixed.t0
    session.status = SessionStatus.completed.rawValue
    context.insert(session)
    for order in 1...9 {
        let set = PulseSchemaV2.StoredWorkoutSet()
        set.order = order
        set.contentExerciseID = "bench-press-barbell"
        set.exerciseName = "Développé couché"
        set.actualWeightKg = 80
        set.actualReps = 8
        set.session = session
        context.insert(set)
    }
}

/// Writes a V3 store: a recovery with an SDNN of 50 and a session imported from Apple Health.
private func writeV3Store(in directory: URL) throws {
    let container = try makeFrozenContainer(PulseSchemaV3.self, synced: PulseSchemaV4.syncedModels, in: directory)
    let context = ModelContext(container)
    let recovery = PulseSchemaV8.StoredDailyRecovery()
    recovery.day = Fixed.calendar.startOfDay(for: Fixed.t0)
    recovery.score = 60
    recovery.createdAt = Fixed.t0
    recovery.updatedAt = Fixed.t0
    recovery.sdnnMs = 50   // l'ancienne ligne V3 porte encore la valeur brute
    context.insert(recovery)
    let session = frozenSession(WorkoutSession(startedAt: Fixed.t0, kind: .run, source: .appleHealth, status: .completed,
                                               title: "Course", createdAt: Fixed.t0, updatedAt: Fixed.t0), in: context)
    context.insert(session)
    try context.save()
}

/// Writes a V4 store: a Pulse session in the synced store and an imported run in the local store.
/// Returns the identifier of the Pulse session.
private func writeV4Store(in directory: URL) throws -> UUID {
    let container = try makeFrozenContainer(PulseSchemaV4.self, synced: PulseSchemaV4.syncedModels,
                                            local: PulseSchemaV4.localModels, in: directory)
    let context = ModelContext(container)
    let session = Sample.session(sets: 2)
    context.insert(frozenSession(session, in: context))
    context.insert(StoredImportedWorkout(Sample.importedRun(startedAt: Fixed.t0.addingTimeInterval(86_400))))
    try context.save()
    return session.id
}

/// Writes a V5 store: a Pulse session and its run track.
private func writeV5Store(in directory: URL) throws -> UUID {
    let container = try makeFrozenContainer(PulseSchemaV5.self, synced: PulseSchemaV5.syncedModels,
                                            local: PulseSchemaV5.localModels, in: directory)
    let context = ModelContext(container)
    let run = Sample.pulseRun()
    context.insert(frozenSession(run, in: context))
    context.insert(StoredRunTrack(Sample.runTrack(sessionID: run.id)))
    try context.save()
    return run.id
}

/// Writes a V7 store: a frozen profile with a first name, with no sleep setting.
private func writeV7Store(in directory: URL, profileID: UUID) throws {
    let container = try makeFrozenContainer(PulseSchemaV7.self, synced: PulseSchemaV7.syncedModels,
                                            local: PulseSchemaV8.localModels, in: directory)
    let context = ModelContext(container)
    let profile = PulseSchemaV7.StoredProfile()
    profile.id = profileID
    profile.firstName = "Mathéo"
    profile.createdAt = Fixed.t0
    context.insert(profile)
    try context.save()
}

/// Writes a V8 store: two scores, two check-ins and two readings for the same day, the second more recent, and a whole run
/// draft in `payload`. Returns the draft.
private func writeV8Store(in directory: URL) throws -> RunDraft {
    let container = try makeFrozenContainer(PulseSchemaV8.self, synced: PulseSchemaV8.syncedModels,
                                            local: PulseSchemaV8.localModels, in: directory)
    let context = ModelContext(container)
    // Midnight of the machine's time zone, the one the `PersistenceStack` repair reads: a sure day, not an estimate.
    let day = Calendar.autoupdatingCurrent.startOfDay(for: Fixed.t0)
    for (index, updatedAt) in [Fixed.t1, Fixed.t2].enumerated() {
        let recovery = PulseSchemaV8.StoredDailyRecovery()
        recovery.day = day
        recovery.score = 60 + Double(index) * 10
        recovery.updatedAt = updatedAt
        context.insert(recovery)
        let checkIn = PulseSchemaV8.StoredCheckIn()
        checkIn.day = day
        checkIn.score = 70 + Double(index) * 10
        checkIn.updatedAt = updatedAt
        context.insert(checkIn)
        let reading = PulseSchemaV8.StoredRecoveryReading()
        reading.day = index == 0 ? day.addingTimeInterval(3_600) : day   // la première, à minuit d'un autre fuseau
        reading.sdnnMs = 45 + Double(index) * 10
        reading.updatedAt = updatedAt
        context.insert(reading)
    }
    let draft = Sample.runDraft()
    let row = PulseSchemaV8.StoredRunDraft()
    row.id = draft.sessionID
    row.payload = try JSONEncoder().encode(draft)
    context.insert(row)
    try context.save()
    return draft
}

/// A V9 store with a check-in: on opening in V10, the data stays and the journal, empty, can be written.
@Test func v9StoreOpensAsV10KeepingDataAndAcceptsJournal() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    do {
        let container = try makeFrozenContainer(PulseSchemaV9.self, synced: PulseSchemaV9.syncedModels,
                                                local: PulseSchemaV9.localModels, in: directory)
        let context = ModelContext(container)
        let checkIn = StoredCheckIn(CheckIn(day: Calendar.autoupdatingCurrent.startOfDay(for: Fixed.t0),
                                            answers: CheckInAnswers(sleep: 3, pain: 4, motivation: 2), score: 64,
                                            createdAt: Fixed.t1, updatedAt: Fixed.t1))
        context.insert(checkIn)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let context = ModelContext(container)
    #expect(try context.fetch(FetchDescriptor<StoredCheckIn>()).map(\.score) == [64])
    #expect(try context.fetchCount(FetchDescriptor<StoredJournalEntry>()) == 0)
    let journal = SwiftDataJournalRepository(modelContainer: container, calendar: .autoupdatingCurrent)
    let day = Calendar.autoupdatingCurrent.startOfDay(for: Fixed.t0)
    try await journal.save(JournalEntry(day: day, tags: [.alcohol], note: nil, createdAt: Fixed.t1, updatedAt: Fixed.t1))
    let nextDay = try #require(Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: day))
    #expect(try await journal.entries(from: day, to: nextDay).map(\.tags) == [[.alcohol]])
}

/// A V10 store with a profile (17.5 kg bar) and the settings of an exercise: on opening in V11, the data stays,
/// the new fields take their default value, then accept the bar, the training age and the long-term goal.
@Test func v10StoreOpensAsV11KeepingDataAndAcceptsNewSettings() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let profileID = UUID()
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    do {
        let container = try makeFrozenContainer(PulseSchemaV10.self, synced: PulseSchemaV10.syncedModels,
                                                local: PulseSchemaV10.localModels, in: directory)
        let context = ModelContext(container)
        let profile = PulseSchemaV10.StoredProfile()
        profile.id = profileID
        profile.barWeightKg = 17.5
        context.insert(profile)
        let settings = PulseSchemaV10.StoredExerciseSettings()
        settings.contentExerciseID = bench.contentID
        settings.incrementKg = 1.25
        context.insert(settings)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profiles = SwiftDataProfileRepository(modelContainer: container)
    var profile = try #require(try await profiles.load())
    #expect(profile.id == profileID && profile.barWeightKg == 17.5)
    #expect(profile.womenBarWeightKg == 15 && profile.ezBarWeightKg == 10 && profile.trapBarWeightKg == 25)
    #expect(profile.trainingAge == nil && profile.trainingAgeSetAt == nil)
    let repository = SwiftDataExerciseSettingsRepository(modelContainer: container)
    var settings = try #require(try await repository.settings(for: bench))
    #expect(settings.incrementKg == 1.25 && settings.barType == nil && settings.longTermGoal == nil)
    #expect(settings.rpeEnabled && settings.progressionEnabled)

    profile.setTrainingAge(.twoToFiveYears, at: Fixed.t1)
    profile.setBarWeightKg(12, for: .ez)
    try await profiles.save(profile)
    settings.barType = .women
    settings.rpeEnabled = false
    settings.longTermGoal = LongTermGoal(weightKg: 100, reps: 5, setAt: Fixed.t1)
    try await repository.save(settings)
    let saved = try #require(try await profiles.load())
    #expect(saved.trainingAge == .twoToFiveYears && saved.trainingAgeSetAt == Fixed.t1 && saved.ezBarWeightKg == 12)
    let savedSettings = try #require(try await repository.settings(for: bench))
    #expect(savedSettings.barType == .women && !savedSettings.rpeEnabled && savedSettings.progressionEnabled)
    #expect(savedSettings.longTermGoal == LongTermGoal(weightKg: 100, reps: 5, setAt: Fixed.t1))
}
