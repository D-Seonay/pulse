import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V11 store with a program (an intervals day from before guidance) and a run track: on opening in V12, everything
/// stays, with no guided intervals or efforts, then the day accepts intervals and the track its efforts.
@Test func v11StoreOpensAsV12KeepingDataAndAcceptsGuidedIntervals() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let programID = UUID()
    let dayID = UUID()
    let sessionID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV11.self, synced: PulseSchemaV11.syncedModels,
                                                local: PulseSchemaV11.localModels, in: directory)
        let context = ModelContext(container)
        let program = PulseSchemaV11.StoredProgram()
        program.id = programID
        program.name = "Course et force"
        program.sessionsPerWeek = 2
        context.insert(program)
        let day = PulseSchemaV11.StoredRoutineDay()
        day.id = dayID
        day.name = "Fractionné"
        day.kind = RoutineDayKind.run.rawValue
        day.runType = RunType.intervals.rawValue
        day.runTargetMinutes = 40
        day.program = program
        context.insert(day)
        let track = PulseSchemaV11.StoredRunTrack()
        track.id = sessionID
        track.elevationGainMeters = 12
        context.insert(track)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let programs = SwiftDataProgramRepository(modelContainer: container)
    var program = try #require(try await programs.program(id: programID))
    var day = try #require(program.days.first { $0.id == dayID })
    #expect(day.runType == .intervals && day.runTargetMinutes == 40 && day.runIntervals == nil)
    let tracks = SwiftDataRunTrackRepository(modelContainer: container)
    var track = try #require(try await tracks.track(for: sessionID))
    #expect(track.elevationGainMeters == 12 && track.intervalEfforts.isEmpty)

    day.runIntervals = .standard
    day.runTargetMinutes = nil
    program.days = program.days.map { $0.id == dayID ? day : $0 }
    try await programs.save(program)
    track.intervalEfforts = [RunIntervalEffort(repetition: 1, seconds: 92, distanceMeters: 400)]
    try await tracks.save(track)
    let saved = try #require(try await programs.program(id: programID)?.days.first { $0.id == dayID })
    #expect(saved.runIntervals == .standard && saved.runTargetMinutes == nil)
    #expect(try await tracks.track(for: sessionID)?.intervalEfforts == [RunIntervalEffort(repetition: 1, seconds: 92,
                                                                                             distanceMeters: 400)])
}

private func makeStoreDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// Opens a container with no migration plan on `synced.store` and `local.store` of `directory`, for a frozen version.
private func makeFrozenContainer(_ version: any VersionedSchema.Type, synced: [any PersistentModel.Type],
                                 local: [any PersistentModel.Type], in directory: URL) throws -> ModelContainer {
    let configurations = [
        ModelConfiguration("synced", schema: Schema(synced), url: directory.appending(path: "synced.store"), cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(local), url: directory.appending(path: "local.store"), cloudKitDatabase: .none)
    ]
    return try ModelContainer(for: Schema(versionedSchema: version), configurations: configurations)
}
