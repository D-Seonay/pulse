import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// Le son des records : une série validée qui bat un record du bench (historique : 60 kg × 12, 70 kg × 5, 70 kg × 5) sonne une
// fois, avec « Son des records » activé ; une série en dessous de l'historique reste muette.

/// La première série de travail du bench, réglée à `weightKg` × `reps`, puis validée.
@MainActor
private func validateBench(_ model: LiveSessionModel, weightKg: Double, reps: Int) async throws -> UUID {
    let exercise = model.session.exercises[0]
    let set = try #require(exercise.sets.first { $0.setType == .working })
    #expect(await model.perform(.edit(exercise: exercise.id, set: set.id, weightKg: .some(weightKg), reps: .some(reps))))
    await model.tap(set: set.id)
    return set.id
}

@MainActor @Test func aSetThatBeatsTheRecordPlaysTheRecordSound() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    _ = try await validateBench(model, weightKg: 75, reps: 5)
    #expect(fixture.sounds.record == 1)
}

@MainActor @Test func moreRepsAtAKnownWeightIsARecordToo() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    _ = try await validateBench(model, weightKg: 70, reps: 6)
    #expect(fixture.sounds.record == 1)
}

@MainActor @Test func aSetBelowTheHistoryStaysSilent() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    _ = try await validateBench(model, weightKg: 50, reps: 5)
    #expect(fixture.sounds.record == 0)
}

/// Le premier passage d'un exercice fonde ses records sans en battre.
@MainActor @Test func aFirstEverSessionPlaysNoRecordSound() async throws {
    let fixture = LiveFixture()
    let model = try await fixture.startedModel()
    _ = try await validateBench(model, weightKg: 75, reps: 5)
    #expect(fixture.sounds.record == 0)
}

@MainActor @Test func theRecordSoundFollowsTheSetting() async throws {
    let fixture = LiveFixture()
    fixture.soundPreferences.setRecordSound(false)
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    _ = try await validateBench(model, weightKg: 75, reps: 5)
    #expect(fixture.sounds.record == 0)
}

@MainActor @Test func revalidatingTheSameSetDoesNotRingTwice() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let setID = try await validateBench(model, weightKg: 75, reps: 5)
    await model.tap(set: setID)
    await model.tap(set: setID)
    #expect(model.session.exercises[0].sets.first { $0.id == setID }?.completedAt != nil)
    #expect(fixture.sounds.record == 1)
}
