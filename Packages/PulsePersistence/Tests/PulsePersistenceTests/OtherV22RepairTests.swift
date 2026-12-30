import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// The other V22 is the schema of the activities branch's TestFlight builds: its fingerprint is the `schema-v22.txt` of that
/// branch (commit 7398e40f), kept as `schema-v22-activities.txt`. It must not drift, or the repair no longer recognizes the
/// stores those builds wrote.
@Test func theOtherV22MatchesTheActivitiesBranchFingerprint() throws {
    let url = try #require(Bundle.module.url(forResource: "schema-v22-activities", withExtension: "txt", subdirectory: "Fixtures"))
    let expected = try String(contentsOf: url, encoding: .utf8)
    #expect(SchemaFingerprint.fileContents(Schema(versionedSchema: PulseSchemaV22Activities.self)) == expected)
}

/// A store of the other V22 with an activity: the migration plan does not know it, the app opens it anyway, as V23, with the
/// activity and its type.
@Test func aStoreOfTheOtherV22OpensAsV23() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let synced = directory.appending(path: "synced.store")
    let sessionID = UUID()
    let start = Date(timeIntervalSince1970: 1_798_412_400)
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV22Activities.syncedModels), url: synced, cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV22Activities.localModels),
                               url: directory.appending(path: "local.store"), cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV22Activities.self),
                                           configurations: configurations)
        let context = ModelContext(container)
        let session = StoredWorkoutSession()
        session.id = sessionID
        session.startedAt = start
        session.endedAt = start.addingTimeInterval(3_600)
        session.kind = SessionKind.activity.rawValue
        session.status = SessionStatus.completed.rawValue
        session.title = "Pilates"
        session.activityType = ActivityType.pilates.rawValue
        context.insert(session)
        context.insert(PulseSchemaV21.StoredRoutineDay())
        try context.save()
    }
    #expect(StoreVersionProbe.hasUnknownVersion(storeAt: synced))

    let container = try PersistenceStack.makeContainer(directory: directory)
    let session = try #require(try await SwiftDataWorkoutRepository(modelContainer: container).session(id: sessionID))
    #expect(session.kind == .activity && session.activityType == .pilates && session.title == "Pilates")
    #expect(!StoreVersionProbe.hasUnknownVersion(storeAt: synced))
}
