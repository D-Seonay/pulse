import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Ce qu'un import iCloud a touché, lu dans l'historique persistant (#275) : seul un import qui apporte des séances, des séries,
/// des exercices perso ou des records fait refaire les records. Le jeton de l'historique est retenu d'un lancement à l'autre.
struct CloudImportHistoryTests {
    private let container: ModelContainer
    private let state = InMemoryImportHistoryStateStore()

    init() throws {
        container = try TestContainer.make()
    }

    /// Un contexte qui écrit comme l'import iCloud : une transaction signée, ce que l'app ne fait jamais.
    private func importContext(author: String = "NSCloudKitMirroringDelegate.import") -> ModelContext {
        let context = ModelContext(container)
        context.author = author
        return context
    }

    private func history() -> CloudImportHistory {
        CloudImportHistory(modelContainer: container, state: state)
    }

    /// Une écriture de l'app dans chaque magasin, puis une première lecture qui pose les jetons.
    private func started() async throws -> CloudImportHistory {
        let context = ModelContext(container)
        context.insert(StoredDailyRecovery(Sample.recovery()))
        context.insert(StoredRunDraft(id: UUID()))
        try context.save()
        let history = history()
        #expect(try await history.importedEntityNames() == nil, "La première lecture ne sait pas ce qui précède")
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
        #expect(try await history.importedEntityNames() == [], "Déjà lu : la lecture suivante repart de là")
    }

    /// Les compléments ou le score venus d'iCloud ne touchent pas aux records.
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

    /// Le nom exact que CloudKit donne à ses transactions n'est pas documenté : toute transaction signée compte.
    @Test func anySignedTransactionCountsAsAnImport() async throws {
        let history = try await started()
        let context = importContext(author: "NSCloudKitMirroringDelegate.somethingElse")
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()
        #expect(try await history.importedEntityNames()?.contains(String(describing: StoredWorkoutSession.self)) == true)
    }

    /// Une séance enregistrée par l'app n'est pas un import : sa fin de séance a déjà refait ses records.
    @Test func theAppsOwnWritesAreNotImports() async throws {
        let history = try await started()
        try await SwiftDataWorkoutRepository(modelContainer: container).save(Sample.session())
        #expect(try await history.importedEntityNames() == [])
    }

    /// Le magasin local n'est jamais synchronisé : il n'est pas relu.
    @Test func theLocalStoreIsNotRead() async throws {
        let history = try await started()
        let context = importContext()
        context.insert(StoredRunDraft(id: UUID()))
        try context.save()
        #expect(try await history.importedEntityNames() == [])
    }

    /// Un import fait app fermée (ou avant la création de la racine) est vu au lancement suivant : le jeton est retenu.
    @Test func importsBetweenTwoLaunchesAreReadAtTheNextLaunch() async throws {
        _ = try await started()
        let context = importContext()
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()

        let nextLaunch = history()
        #expect(try await nextLaunch.importedEntityNames()?.contains(String(describing: StoredWorkoutSession.self)) == true)
        #expect(try await nextLaunch.importedEntityNames() == [])
    }

    /// Les jetons survivent dans la suite de préférences ; une suite vidée (suppression totale) repart de zéro.
    @Test func theStateIsKeptInThePreferences() throws {
        let suite = "CloudImportHistoryTests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = UserDefaultsImportHistoryStateStore(suiteName: suite)
        #expect(store.load() == nil)
        store.save(Data([1, 2, 3]))
        #expect(UserDefaultsImportHistoryStateStore(suiteName: suite).load() == Data([1, 2, 3]))
    }

    /// Un historique illisible ou sans réponse compte comme un import qui touche aux records : mieux vaut un recalcul de trop.
    @Test func anUnknownImportAffectsTheRecords() {
        #expect(DataChangeObserver.affectsRecords(importedEntities: nil))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredPersonalRecord.self)]))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredUserExercise.self)]))
    }
}
