import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

// Each test writes synced rows « à l'ancienne », as before M8a: the repositories no longer write like that.

/// Synced score from before M8a: the six raw values are still in the row.
private func legacyRecovery(sdnnMs: Double = 50) -> StoredDailyRecovery {
    let recovery = Sample.recovery(day: Fixed.calendar.startOfDay(for: Fixed.t0))
    let row = StoredDailyRecovery(recovery)
    row.sdnnMs = sdnnMs
    row.sdnnBaselineMs = recovery.sdnnBaselineMs
    row.restingHeartRate = recovery.restingHeartRate
    row.restingHeartRateBaseline = recovery.restingHeartRateBaseline
    row.asleepMinutes = recovery.asleepMinutes
    row.deepMinutes = recovery.deepMinutes
    return row
}

/// Apple Health run from before M8a, kept in the synced store.
private func legacyRun(startedAt: Date = Fixed.t0) -> StoredWorkoutSession {
    StoredWorkoutSession(Sample.importedRun(startedAt: startedAt))   // source `appleHealth`
}

private func hasNoRawValue(_ row: StoredDailyRecovery) -> Bool {
    row.sdnnMs == nil && row.sdnnBaselineMs == nil && row.restingHeartRate == nil && row.restingHeartRateBaseline == nil
        && row.asleepMinutes == nil && row.deepMinutes == nil
}

private func syncedHealthRuns(_ context: ModelContext) throws -> Int {
    let health = SessionSource.appleHealth.rawValue
    return try context.fetchCount(FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate { $0.source == health }))
}

@Test func movesRawNightValuesToTheDevice() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    context.insert(legacyRecovery())
    try context.save()
    let moved = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    #expect(moved)
    let check = ModelContext(box.container)
    let synced = try #require(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).first)
    #expect(hasNoRawValue(synced))
    #expect(synced.score == 72 && synced.hrvScore == 80)
    let read = try await SwiftDataRecoveryRepository(modelContainer: box.container, calendar: Fixed.calendar)
        .dailyRecoveries(from: .distantPast, to: .distantFuture)
    #expect(read.count == 1 && read[0].sdnnMs == 50 && read[0].restingHeartRateBaseline == 50 && read[0].deepMinutes == 80)
}

@Test func localReadingWinsOverAnOldSyncedValue() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = legacyRecovery(sdnnMs: 50)
    context.insert(row)
    var newer = row.toDomain()
    newer.sdnnMs = 55
    context.insert(StoredRecoveryReading(day: row.day, from: newer, at: Fixed.t2))
    try context.save()
    _ = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    let check = ModelContext(box.container)
    let readings = try check.fetch(FetchDescriptor<StoredRecoveryReading>())
    #expect(readings.count == 1 && readings.first?.sdnnMs == 55)
    let synced = try #require(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).first)
    #expect(hasNoRawValue(synced))
}

/// The local reading of the day was written elsewhere (New York midnight, with its key): the old synced value of the same
/// civil day, Paris midnight, does not become a second reading.
@Test func aLocalReadingOfTheSameCivilDayWinsAcrossTimeZones() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = legacyRecovery(sdnnMs: 50)
    row.dayKey = DayKey.key(for: row.day, calendar: Fixed.calendar)
    context.insert(row)
    var newYork = Calendar(identifier: .gregorian)
    newYork.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
    let newYorkMidnight = try #require(DayKey.date(for: row.dayKey ?? "", calendar: newYork))
    var newer = row.toDomain()
    newer.sdnnMs = 55
    context.insert(StoredRecoveryReading(day: newYorkMidnight, dayKey: row.dayKey, from: newer, at: Fixed.t2))
    try context.save()
    _ = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    let readings = try ModelContext(box.container).fetch(FetchDescriptor<StoredRecoveryReading>())
    #expect(readings.map(\.sdnnMs) == [55])
}

@Test func movesImportedRunsAndDropsDeletedOnes() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let alive = legacyRun()
    let deleted = legacyRun(startedAt: Fixed.t1)
    deleted.deletedAt = Fixed.t2
    context.insert(alive)
    context.insert(deleted)
    try context.save()
    let moved = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    #expect(moved)
    let check = ModelContext(box.container)
    #expect(try syncedHealthRuns(check) == 0)
    let imported = try check.fetch(FetchDescriptor<StoredImportedWorkout>())
    #expect(imported.map(\.id) == [alive.id])
    #expect(imported.first?.distanceMeters == 8_000 && imported.first?.averageHeartRate == 151)
    #expect(imported.first?.updatedAt == Fixed.t2 && imported.first?.createdAt == Fixed.t1)
}

@Test func doesNotDuplicateAnAlreadyMovedRun() async throws {   // Review Focus 3
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let run = legacyRun()
    context.insert(run)
    context.insert(StoredImportedWorkout(run.toDomain()))
    try context.save()
    _ = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    let check = ModelContext(box.container)
    #expect(try syncedHealthRuns(check) == 0)
    let imported = try check.fetch(FetchDescriptor<StoredImportedWorkout>())
    #expect(imported.map(\.id) == [run.id])
}

@Test func movesHealthWeighInsAndKeepsManualOnes() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let health = StoredBodyMeasurement(Sample.measurement())
    var manualValue = Sample.measurement(date: Fixed.t1)
    manualValue.source = .manual
    manualValue.healthKitUUID = nil
    let manual = StoredBodyMeasurement(manualValue)
    context.insert(health)
    context.insert(manual)
    try context.save()
    let moved = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    #expect(moved)
    let check = ModelContext(box.container)
    let synced = try check.fetch(FetchDescriptor<StoredBodyMeasurement>())
    #expect(synced.map(\.id) == [manual.id])
    let imported = try check.fetch(FetchDescriptor<StoredImportedBodyMeasurement>())
    #expect(imported.map(\.id) == [health.id])
    #expect(imported.first?.weightKg == 78.4 && imported.first?.bodyFatPercent == 15.2)
}

@Test func relocatingTwiceChangesNothing() async throws {   // Review Focus 4
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    context.insert(legacyRecovery())
    context.insert(legacyRun())
    context.insert(StoredBodyMeasurement(Sample.measurement()))
    try context.save()
    let relocation = SwiftDataHealthDataRelocation(modelContainer: box.container)
    #expect(try await relocation.relocate())
    let firstStamp = try #require(try ModelContext(box.container).fetch(FetchDescriptor<StoredDailyRecovery>()).first).updatedAt
    #expect(try await relocation.relocate() == false)
    let check = ModelContext(box.container)
    let synced = try #require(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).first)
    #expect(synced.updatedAt == firstStamp && synced.updatedAt == Fixed.t2)
    #expect(try check.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 1)
    #expect(try check.fetchCount(FetchDescriptor<StoredImportedWorkout>()) == 1)
    #expect(try check.fetchCount(FetchDescriptor<StoredImportedBodyMeasurement>()) == 1)
}

@Test func nothingToMoveReturnsFalse() async throws {
    let box = try ModelContainerBox()
    try await SwiftDataRecoveryRepository(modelContainer: box.container, calendar: Fixed.calendar).save(Sample.recovery())
    try await SwiftDataWorkoutRepository(modelContainer: box.container).save(Sample.session())
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate() == false)
}

@Test func softDeletedNightIsClearedWithoutReading() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = legacyRecovery()
    row.deletedAt = Fixed.t2
    context.insert(row)
    try context.save()
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate())
    let check = ModelContext(box.container)
    #expect(try check.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 0)
    let synced = try #require(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).first)
    #expect(hasNoRawValue(synced))
}

@Test func softDeletedHealthWeighInIsDroppedWithoutCopy() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = StoredBodyMeasurement(Sample.measurement())
    row.deletedAt = Fixed.t2
    context.insert(row)
    try context.save()
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate())
    let check = ModelContext(box.container)
    #expect(try check.fetchCount(FetchDescriptor<StoredBodyMeasurement>()) == 0)
    #expect(try check.fetchCount(FetchDescriptor<StoredImportedBodyMeasurement>()) == 0)
}

@Test func healthSessionLeavesWithItsSets() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    var session = Sample.session()
    session.source = .appleHealth
    let row = StoredWorkoutSession(session)
    context.insert(row)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<StoredWorkoutSet>()) == 9)
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate())
    let check = ModelContext(box.container)
    #expect(try syncedHealthRuns(check) == 0)
    #expect(try check.fetchCount(FetchDescriptor<StoredWorkoutSet>()) == 0)
    #expect(try check.fetch(FetchDescriptor<StoredImportedWorkout>()).map(\.id) == [row.id])
}

@Test(arguments: [false, true]) func latestSyncedRowOfADayWins(newerFirst: Bool) async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let older = legacyRecovery(sdnnMs: 40)
    older.updatedAt = Fixed.t1
    let newer = legacyRecovery(sdnnMs: 60)
    newer.updatedAt = Fixed.t2
    // In one of the two cases, the oldest row comes first by identifier as well as by insertion order:
    // the store's read order must not decide.
    let first = newerFirst ? newer : older
    let second = newerFirst ? older : newer
    first.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
    second.id = try #require(UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF"))
    context.insert(first)
    context.insert(second)
    try context.save()
    _ = try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate()
    let check = ModelContext(box.container)
    let readings = try check.fetch(FetchDescriptor<StoredRecoveryReading>())
    #expect(readings.count == 1 && readings.first?.sdnnMs == 60)
    #expect(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).allSatisfy(hasNoRawValue))
}

private struct SyncedPhaseFailure: Error {}

private func syncedHealthWeighIns(_ context: ModelContext) throws -> Int {
    let health = MeasurementSource.appleHealth.rawValue
    return try context.fetchCount(FetchDescriptor<StoredBodyMeasurement>(predicate: #Predicate { $0.source == health }))
}

/// Two phases per step (Review M8a, point 1): if the removal on the synced side fails, the local copies stay saved and
/// the synced store has not changed; the next run only clears or deletes, with no duplicate.
@Test func failedSyncedPhaseKeepsLocalCopiesAndNextPassOnlyClears() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    context.insert(legacyRecovery())
    context.insert(legacyRun())
    context.insert(StoredBodyMeasurement(Sample.measurement()))
    try context.save()
    let relocation = SwiftDataHealthDataRelocation(modelContainer: box.container)
    await relocation.failSyncedPhase(with: SyncedPhaseFailure())
    await #expect(throws: SyncedPhaseFailure.self) { try await relocation.relocate() }
    let afterFailure = ModelContext(box.container)
    #expect(try afterFailure.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 1)
    #expect(try afterFailure.fetchCount(FetchDescriptor<StoredImportedWorkout>()) == 1)
    #expect(try afterFailure.fetchCount(FetchDescriptor<StoredImportedBodyMeasurement>()) == 1)
    let untouched = try #require(try afterFailure.fetch(FetchDescriptor<StoredDailyRecovery>()).first)
    #expect(untouched.sdnnMs == 50)
    #expect(try syncedHealthRuns(afterFailure) == 1 && syncedHealthWeighIns(afterFailure) == 1)

    await relocation.failSyncedPhase(with: nil)
    #expect(try await relocation.relocate())
    let check = ModelContext(box.container)
    #expect(try check.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 1)
    #expect(try check.fetchCount(FetchDescriptor<StoredImportedWorkout>()) == 1)
    #expect(try check.fetchCount(FetchDescriptor<StoredImportedBodyMeasurement>()) == 1)
    #expect(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).allSatisfy(hasNoRawValue))
    #expect(try syncedHealthRuns(check) == 0 && syncedHealthWeighIns(check) == 0)
}

/// State left by a first phase saved without the second: the local copy and the synced row coexist.
@Test func alreadyCopiedWeighInIsOnlyDeleted() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = StoredBodyMeasurement(Sample.measurement())
    context.insert(row)
    context.insert(StoredImportedBodyMeasurement(row.toDomain()))
    try context.save()
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate())
    let check = ModelContext(box.container)
    #expect(try syncedHealthWeighIns(check) == 0)
    #expect(try check.fetch(FetchDescriptor<StoredImportedBodyMeasurement>()).map(\.id) == [row.id])
}

/// Same state for a night: the local reading already written stays alone, the synced row is cleared.
@Test func alreadyCopiedNightIsOnlyCleared() async throws {
    let box = try ModelContainerBox()
    let context = ModelContext(box.container)
    let row = legacyRecovery()
    context.insert(row)
    context.insert(StoredRecoveryReading(day: row.day, from: row.toDomain(), at: row.updatedAt))
    try context.save()
    #expect(try await SwiftDataHealthDataRelocation(modelContainer: box.container).relocate())
    let check = ModelContext(box.container)
    #expect(try check.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 1)
    #expect(try check.fetch(FetchDescriptor<StoredDailyRecovery>()).allSatisfy(hasNoRawValue))
}
