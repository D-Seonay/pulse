import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// What an iCloud import touched, read in the persistent history (#275): only an import that brings sessions, sets,
/// custom exercises or records makes the records be redone. The history token is kept from one launch to the next.
struct CloudImportHistoryTests {
    private let container: ModelContainer
    private let state = InMemoryImportHistoryStateStore()

    init() throws {
        container = try TestContainer.make()
    }

    /// A context that writes like the iCloud import: a signed transaction, which the app never does.
    private func importContext(author: String = "NSCloudKitMirroringDelegate.import") -> ModelContext {
        let context = ModelContext(container)
        context.author = author
        return context
    }

    private func history() -> CloudImportHistory {
        CloudImportHistory(modelContainer: container, state: state)
    }

    /// An app write in each store, then a first read that sets the tokens.
    private func started() async throws -> CloudImportHistory {
        let context = ModelContext(container)
        context.insert(StoredDailyRecovery(Sample.recovery()))
        context.insert(StoredRunDraft(id: UUID()))
        try context.save()
        let history = history()
        #expect(try await history.importedEntityNames() == nil, "The first read does not know what comes before")
        return history
    }

    @Test func theFirstReadStartsFromTheCurrentTokens() async throws {
        let history = try await started()
        #expect(try await history.importedEntityNames() == [])
    }

    @Test func anImportOfSessionsIsReadOnceAndAffectsTheRecords() async throws {
        let history = try await started()
        let context = importContext()
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()

        let names = try #require(try await history.importedEntityNames())
        #expect(names.contains(String(describing: StoredWorkoutSession.self)))
        #expect(names.contains(String(describing: StoredWorkoutSet.self)))
        #expect(DataChangeObserver.affectsRecords(importedEntities: names))
        #expect(try await history.importedEntityNames() == [], "Already read: the next read starts again from there")
    }

    /// Supplements or the score coming from iCloud do not touch the records.
    @Test func anImportWithoutSessionsDoesNotAffectTheRecords() async throws {
        let history = try await started()
        let context = importContext()
        context.insert(StoredSupplementIntake(Sample.intake(supplementID: UUID())))
        context.insert(StoredDailyRecovery(Sample.recovery(day: Fixed.t2)))
        try context.save()

        let names = try #require(try await history.importedEntityNames())
        #expect(names == [String(describing: StoredSupplementIntake.self), String(describing: StoredDailyRecovery.self)])
        #expect(!DataChangeObserver.affectsRecords(importedEntities: names))
    }

    /// The exact name CloudKit gives its transactions is not documented: any signed transaction counts.
    @Test func anySignedTransactionCountsAsAnImport() async throws {
        let history = try await started()
        let context = importContext(author: "NSCloudKitMirroringDelegate.somethingElse")
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()
        #expect(try await history.importedEntityNames()?.contains(String(describing: StoredWorkoutSession.self)) == true)
    }

    /// A session saved by the app is not an import: its session end has already redone its records.
    @Test func theAppsOwnWritesAreNotImports() async throws {
        let history = try await started()
        try await SwiftDataWorkoutRepository(modelContainer: container).save(Sample.session())
        #expect(try await history.importedEntityNames() == [])
    }

    /// The local store is never synced: it is not read again.
    @Test func theLocalStoreIsNotRead() async throws {
        let history = try await started()
        let context = importContext()
        context.insert(StoredRunDraft(id: UUID()))
        try context.save()
        #expect(try await history.importedEntityNames() == [])
    }

    /// An import made while the app was closed (or before the root was created) is seen at the next launch: the token is kept.
    @Test func importsBetweenTwoLaunchesAreReadAtTheNextLaunch() async throws {
        _ = try await started()
        let context = importContext()
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()

        let nextLaunch = history()
        #expect(try await nextLaunch.importedEntityNames()?.contains(String(describing: StoredWorkoutSession.self)) == true)
        #expect(try await nextLaunch.importedEntityNames() == [])
    }

    /// The tokens survive in the preferences suite; an emptied suite (full erase) starts over from zero.
    @Test func theStateIsKeptInThePreferences() throws {
        let suite = "CloudImportHistoryTests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = UserDefaultsImportHistoryStateStore(suiteName: suite)
        #expect(store.load() == nil)
        store.save(Data([1, 2, 3]))
        #expect(UserDefaultsImportHistoryStateStore(suiteName: suite).load() == Data([1, 2, 3]))
    }

    /// An unreadable history or one with no answer counts as an import that touches records: better one recompute too many.
    @Test func anUnknownImportAffectsTheRecords() {
        #expect(DataChangeObserver.affectsRecords(importedEntities: nil))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredPersonalRecord.self)]))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredUserExercise.self)]))
    }
}
