import CoreData
import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Ce qu'un enregistrement de `context` a touché, lu comme l'observateur le lit.
@MainActor
private func savedEntities(in context: ModelContext, _ write: () throws -> Void) throws -> Set<String>? {
    let names = Captured()
    let token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { notification in
        names.value = DataChangeObserver.entityNames(in: notification.userInfo)
    }
    defer { NotificationCenter.default.removeObserver(token) }
    try write()
    try context.save()
    return try #require(names.value)
}

/// Ce que l'observateur du test a lu ; écrit pendant `save()`, sur le même fil.
private final class Captured: @unchecked Sendable {
    var value: Set<String>??
}

/// Les brouillons de la course et de la séance, réécrits en continu, ne font pas tout relire ; un score, si.
@MainActor
@Test func onlyDraftWritesAreIgnored() throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let draftOnly = try savedEntities(in: context) {
        context.insert(StoredRunDraft(id: UUID()))
    }
    #expect(draftOnly == [String(describing: StoredRunDraft.self)])
    #expect(!DataChangeObserver.isRelevant(entityNames: draftOnly))

    let score = try savedEntities(in: context) {
        context.insert(StoredDailyRecovery(Sample.recovery()))
    }
    #expect(DataChangeObserver.isRelevant(entityNames: score))
    #expect(DataChangeObserver.isRelevant(entityNames: [String(describing: StoredRunDraftChunk.self), "StoredWorkoutSession"]))
    #expect(DataChangeObserver.isRelevant(entityNames: nil))
}

/// Un changement de fuseau prévient aussi, comme un changement extérieur : le jour civil a pu changer, pas les records ; un
/// enregistrement de l'app prévient comme un enregistrement.
@MainActor
@Test func aTimeZoneChangeIsAnExternalChange() throws {
    let center = NotificationCenter()
    let kinds = Kinds()
    let observer = DataChangeObserver(center: center) { kinds.append($0) }
    center.post(name: .NSSystemTimeZoneDidChange, object: nil)
    center.post(name: ModelContext.didSave, object: nil, userInfo: nil)
    #expect(kinds.value == [.external(affectsRecords: false), .save])
    withExtendedLifetime(observer) {}
}

private final class Kinds: @unchecked Sendable {
    private let lock = NSLock()
    private var kinds: [DataChangeObserver.Kind] = []

    var value: [DataChangeObserver.Kind] { lock.withLock { kinds } }

    func append(_ kind: DataChangeObserver.Kind) { lock.withLock { kinds.append(kind) } }
}

/// Le chemin d'un import iCloud terminé (#275) : l'historique dit si l'import touche aux records ; un historique illisible, ou
/// pas de lecteur, compte comme un import qui y touche.
struct DataChangeObserverImportTests {
    private struct Unreadable: Error {}

    /// Le genre de changement annoncé pour un import, avec ce que rend la lecture de l'historique.
    private func kindAfterAnImport(reading: DataChangeObserver.ImportedEntities?) async -> DataChangeObserver.Kind? {
        let center = NotificationCenter()
        let (stream, continuation) = AsyncStream.makeStream(of: DataChangeObserver.Kind.self)
        let observer = DataChangeObserver(center: center, importedEntities: reading, isFinishedImport: { _ in true },
                                          onChange: { continuation.yield($0) })
        center.post(name: NSPersistentCloudKitContainer.eventChangedNotification, object: nil)
        var iterator = stream.makeAsyncIterator()
        let kind = await iterator.next()
        withExtendedLifetime(observer) {}
        return kind
    }

    @Test func anImportOfSessionsAffectsTheRecords() async {
        let kind = await kindAfterAnImport { [String(describing: StoredWorkoutSet.self)] }
        #expect(kind == .external(affectsRecords: true))
    }

    @Test func anImportOfSupplementsDoesNotAffectTheRecords() async {
        let kind = await kindAfterAnImport { [String(describing: StoredSupplementIntake.self)] }
        #expect(kind == .external(affectsRecords: false))
    }

    @Test func anUnreadableHistoryAffectsTheRecords() async {
        #expect(await kindAfterAnImport { throw Unreadable() } == .external(affectsRecords: true))
        #expect(await kindAfterAnImport { nil } == .external(affectsRecords: true))
        #expect(await kindAfterAnImport(reading: nil) == .external(affectsRecords: true))
    }

    /// Un événement d'iCloud qui n'est pas un import terminé et réussi ne dit rien.
    @MainActor
    @Test func otherCloudEventsSayNothing() {
        let center = NotificationCenter()
        let kinds = Kinds()
        let observer = DataChangeObserver(center: center, importedEntities: nil, isFinishedImport: { _ in false },
                                          onChange: { kinds.append($0) })
        center.post(name: NSPersistentCloudKitContainer.eventChangedNotification, object: nil)
        #expect(kinds.value.isEmpty)
        #expect(!DataChangeObserver.isFinishedImport(Notification(name: NSPersistentCloudKitContainer.eventChangedNotification)))
        withExtendedLifetime(observer) {}
    }

    /// Au lancement, les imports faits app fermée : rien à dire sans import, sinon le même genre de changement.
    @Test func theLaunchReadsTheImportsMadeWhileClosed() async {
        let nothing = DataChangeObserver(importedEntities: { [] }, onChange: { _ in })
        #expect(await nothing.importsSinceLastRead() == nil)
        let sessions = DataChangeObserver(importedEntities: { [String(describing: StoredWorkoutSession.self)] }, onChange: { _ in })
        #expect(await sessions.importsSinceLastRead() == .external(affectsRecords: true))
        let journal = DataChangeObserver(importedEntities: { [String(describing: StoredJournalEntry.self)] }, onChange: { _ in })
        #expect(await journal.importsSinceLastRead() == .external(affectsRecords: false))
        let unreadable = DataChangeObserver(importedEntities: { throw Unreadable() }, onChange: { _ in })
        #expect(await unreadable.importsSinceLastRead() == .external(affectsRecords: true))
    }
}
