import Foundation
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing
@testable import TrainFeature

// Correcting a session's start and end from the « Modifier » sheet: `hevyPush` comes from SessionDetailModelTests.

@MainActor @Test func correctionSavesNewTimesAndDuration() async throws {
    let fixture = TrainFixture()
    let session = try await hevyPush(fixture)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.endedAt = session.startedAt.addingTimeInterval(75 * 60)
    try await model.save(correction)
    let saved = try #require(try await fixture.environment.workouts.session(id: session.id))
    #expect(saved.endedAt == correction.endedAt && saved.durationMinutes == 75)
    #expect(model.session?.durationMinutes == 75)
}

@MainActor @Test func correctionWithInvalidTimesWritesNothing() async throws {
    let fixture = TrainFixture()
    let session = try await hevyPush(fixture)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.endedAt = session.startedAt.addingTimeInterval(-60)
    correction.note = "Corrigée"
    #expect(model.timesProblem(of: correction) == "La fin doit venir après le début.")
    await #expect(throws: SessionDetailError.invalidTimes) { try await model.save(correction) }
    #expect(try await fixture.environment.workouts.session(id: session.id) == session)
}

@MainActor @Test func correctionOfTimesRewritesTheAppleHealthWorkout() async throws {
    let writer = StubWorkoutHealthWriter()
    let fixture = TrainFixture(healthWriter: writer)
    var session = try await fixture.log(on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
    let old = UUID()
    session.healthKitUUID = old.uuidString
    try await fixture.environment.workouts.save(session)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.startedAt = session.startedAt.addingTimeInterval(15 * 60)
    try await model.save(correction)
    #expect(await writer.deleted == [old])
    let entry = try #require(await writer.saved.values.first)
    #expect(entry.start == correction.startedAt && entry.end == correction.endedAt)
    let saved = try #require(try await fixture.environment.workouts.session(id: session.id))
    #expect(saved.healthKitUUID != nil && saved.healthKitUUID != old.uuidString)
}

@MainActor @Test func correctionOfTimesKeepsTheRecordMarks() async throws {
    let fixture = TrainFixture(healthWriter: StubWorkoutHealthWriter())
    try await fixture.log(on: TrainClock.date(month: 10, day: 5, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 5)])
    var session = try await hevyPush(fixture)
    session.source = .pulse
    session.healthKitUUID = UUID().uuidString
    try await fixture.environment.workouts.save(session)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.sets[1].weightKg = 90
    correction.endedAt = session.startedAt.addingTimeInterval(45 * 60)
    try await model.save(correction)
    let saved = try #require(try await fixture.environment.workouts.session(id: session.id))
    // The Health rewrite stores the session re-read after the records pass: its record marks survive.
    #expect(saved.sets.first { $0.order == 2 }?.isPersonalRecord == true)
}

@MainActor @Test func correctionWithoutTimeChangeLeavesAppleHealthAlone() async throws {
    let writer = StubWorkoutHealthWriter()
    let fixture = TrainFixture(healthWriter: writer)
    var session = try await fixture.log(on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
    session.healthKitUUID = UUID().uuidString
    try await fixture.environment.workouts.save(session)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.note = "Corrigée"
    try await model.save(correction)
    #expect(await writer.deleted.isEmpty)
    #expect(await writer.saved.isEmpty)
}

@MainActor @Test func aSessionWithoutAnEndCanStillHaveItsNoteCorrected() async throws {
    let fixture = TrainFixture()
    var session = try await hevyPush(fixture)
    session.endedAt = nil
    try await fixture.environment.workouts.save(session)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    var correction = try #require(model.correction())
    correction.note = "Corrigée"
    #expect(model.timesProblem(of: correction) == nil)
    try await model.save(correction)
    let saved = try #require(try await fixture.environment.workouts.session(id: session.id))
    #expect(saved.note == "Corrigée" && saved.endedAt == nil)
}
