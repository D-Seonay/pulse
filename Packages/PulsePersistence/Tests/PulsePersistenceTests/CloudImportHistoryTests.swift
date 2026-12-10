import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Ce qu'un import iCloud a touché, lu dans l'historique persistant (#275) : seul un import qui apporte des séances, des séries,
/// des exercices perso ou des records fait refaire les records.
struct CloudImportHistoryTests {
    /// Un contexte qui écrit comme l'import iCloud : même auteur de transaction.
    private func importContext(_ container: ModelContainer) -> ModelContext {
        let context = ModelContext(container)
        context.author = CloudImportHistory.importAuthor
        return context
    }

    @Test func anImportOfSessionsIsReadOnceAndAffectsTheRecords() async throws {
        let container = try TestContainer.make()
        let history = CloudImportHistory(modelContainer: container)
        let context = importContext(container)
        let session = StoredWorkoutSession(Sample.session())
        context.insert(session)
        try context.save()

        let names = try await history.importedEntityNames()
        #expect(names.contains(String(describing: StoredWorkoutSession.self)))
        #expect(names.contains(String(describing: StoredWorkoutSet.self)))
        #expect(DataChangeObserver.affectsRecords(importedEntities: names))
        // Déjà lu : la lecture suivante repart de là.
        #expect(try await history.importedEntityNames().isEmpty)
    }

    /// Les compléments, le score ou le journal venus d'iCloud ne touchent pas aux records.
    @Test func anImportWithoutSessionsDoesNotAffectTheRecords() async throws {
        let container = try TestContainer.make()
        let history = CloudImportHistory(modelContainer: container)
        let context = importContext(container)
        context.insert(StoredSupplementIntake(Sample.intake(supplementID: UUID())))
        context.insert(StoredDailyRecovery(Sample.recovery()))
        try context.save()

        let names = try await history.importedEntityNames()
        #expect(names == [String(describing: StoredSupplementIntake.self), String(describing: StoredDailyRecovery.self)])
        #expect(!DataChangeObserver.affectsRecords(importedEntities: names))
    }

    /// Une séance enregistrée par l'app n'est pas un import : sa fin de séance a déjà refait ses records.
    @Test func theAppsOwnWritesAreNotImports() async throws {
        let container = try TestContainer.make()
        let history = CloudImportHistory(modelContainer: container)
        try await SwiftDataWorkoutRepository(modelContainer: container).save(Sample.session())
        #expect(try await history.importedEntityNames().isEmpty)
    }

    /// Ce qui a été écrit avant le départ de la lecture (lancements précédents) n'est pas relu.
    @Test func writesBeforeTheStartAreNotRead() async throws {
        let container = try TestContainer.make()
        let context = importContext(container)
        context.insert(StoredWorkoutSession(Sample.session()))
        try context.save()
        let history = CloudImportHistory(modelContainer: container)
        #expect(try await history.importedEntityNames().isEmpty)
    }

    /// Un historique illisible, ou sans réponse, compte comme un import qui touche aux records : mieux vaut un recalcul de trop.
    @Test func anUnknownImportAffectsTheRecords() {
        #expect(DataChangeObserver.affectsRecords(importedEntities: nil))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredPersonalRecord.self)]))
        #expect(DataChangeObserver.affectsRecords(importedEntities: [String(describing: StoredUserExercise.self)]))
    }
}
