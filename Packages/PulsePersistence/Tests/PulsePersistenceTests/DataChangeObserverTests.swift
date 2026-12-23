import CoreData
import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// What a save of `context` touched, read the way the observer reads it.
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

/// What the test's observer read; written during `save()`, on the same thread.
private final class Captured: @unchecked Sendable {
    var value: Set<String>??
}

/// The run and session drafts, rewritten continuously, do not make everything be reread; a score does.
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

/// A time zone change also notifies, like an outside change: the civil day may have changed, the records not; a
/// save by the app notifies like a save.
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

/// The path of a finished iCloud import (#275): the history says whether the import touches records; an unreadable history, or
/// no reader, counts as an import that touches them.
struct DataChangeObserverImportTests {
    private struct Unreadable: Error {}

    /// The kind of change announced for an import, given what the history read returns.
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

    /// An iCloud event that is not a finished, successful import says nothing.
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

    /// At launch, the imports made while the app was closed: nothing to say without an import, otherwise the same kind of change.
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
