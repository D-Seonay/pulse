import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V22 store with a strength session from before activities: opened as V23, the session stays and reads back without an
/// activity type; an activity saved afterwards keeps its type.
@Test func v22StoreOpensAsV23WithoutActivityType() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let sessionID = UUID()
    let start = Date(timeIntervalSince1970: 1_798_412_400)
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV22.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV22.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV22.self), configurations: configurations)
        let context = ModelContext(container)
        let session = PulseSchemaV22.StoredWorkoutSession()
        session.id = sessionID
        session.startedAt = start
        session.endedAt = start.addingTimeInterval(3_600)
        session.status = SessionStatus.completed.rawValue
        session.title = "Push"
        context.insert(session)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let workouts = SwiftDataWorkoutRepository(modelContainer: container)
    let session = try #require(try await workouts.session(id: sessionID))
    #expect(session.kind == .strength && session.title == "Push" && session.activityType == nil)

    let activity = WorkoutSession(startedAt: start.addingTimeInterval(86_400), endedAt: start.addingTimeInterval(90_000),
                                  kind: .activity, source: .pulse, status: .completed, title: "Pilates", overallRPE: 3,
                                  durationMinutes: 60, activityType: .pilates, createdAt: start, updatedAt: start)
    try await workouts.save(activity)
    let read = try #require(try await workouts.session(id: activity.id))
    #expect(read.kind == .activity && read.activityType == .pilates && read.overallRPE == 3)
}
