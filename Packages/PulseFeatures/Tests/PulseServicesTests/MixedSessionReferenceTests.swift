import Foundation
import PulseDomain
import PulseTestSupport
import Testing

@testable import PulseServices

/// Only a session the mixed flow saved is the reference of the next one: a strength session logged on the same day (past
/// session, older app version) is skipped by the recap, the pending recap and the prefilled loads.
@Suite(.timeLimit(.minutes(1)))
struct MixedSessionReferenceTests {
    typealias Fix = MixedSessionFixture

    @Test func aStrengthSessionOfTheSameDayIsNoReference() async throws {
        let workouts = InMemoryWorkoutRepository()
        try await workouts.save(Self.mixedSession(daysBefore: 7, seconds: 200, wallBallKg: 9))
        try await workouts.save(Self.fallbackSession(daysBefore: 1))
        let fixture = Fix(workouts: workouts)
        #expect(await fixture.service.lastLoads(routineDayID: Fix.day.id, circuit: Fix.circuit) == [2: 9])

        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 190) }
        await fixture.tick(after: MixedSessionService.undoWindow)
        let recap = try #require(await fixture.service.recap(sessionID: sessionID, circuit: Fix.circuit))
        #expect(recap.rows.map(\.deltaSeconds) == Array(repeating: -10, count: 6))
        let pending = try #require(await fixture.service.pendingRecap())
        #expect(pending.recap.rows.map(\.deltaSeconds) == Array(repeating: -10, count: 6))
    }

    @Test func withOnlyAStrengthSessionOfTheDayThereIsNoComparison() async throws {
        let workouts = InMemoryWorkoutRepository()
        try await workouts.save(Self.fallbackSession(daysBefore: 1))
        let fixture = Fix(workouts: workouts)
        #expect(await fixture.service.lastLoads(routineDayID: Fix.day.id, circuit: Fix.circuit).isEmpty)
    }

    /// A completed mixed session of the fixture's day: every step done in `seconds`, wall balls at `wallBallKg`.
    static func mixedSession(daysBefore: Double, seconds: Int, wallBallKg: Double) -> WorkoutSession {
        let startedAt = Fix.start.addingTimeInterval(-daysBefore * 86_400)
        let sets = Fix.circuit.sequence.enumerated().map { order, position in
            WorkoutSet(order: order, exercise: .content(id: position.step.exerciseID), exerciseName: position.step.exerciseID,
                       setType: .working, actualWeightKg: position.step.loadKg == nil ? nil : wallBallKg,
                       durationSeconds: seconds)
        }
        return WorkoutSession(startedAt: startedAt, kind: .strength, source: .pulse, status: .completed,
                              routineDayID: Fix.day.id, title: Fix.day.name, sets: sets, createdAt: startedAt, updatedAt: startedAt)
    }

    /// A strength session of the fixture's day from its fallback stations, as « Saisir une séance passée » saves it.
    static func fallbackSession(daysBefore: Double) -> WorkoutSession {
        let startedAt = Fix.start.addingTimeInterval(-daysBefore * 86_400)
        let sets = [("skierg", nil), ("wall-balls", 20.0)].enumerated().map { order, entry in
            WorkoutSet(order: order, exercise: .content(id: entry.0), exerciseName: entry.0, setType: .working,
                       actualWeightKg: entry.1, actualReps: 10, durationSeconds: 60)
        }
        return WorkoutSession(startedAt: startedAt, kind: .strength, source: .pulse, status: .completed,
                              routineDayID: Fix.day.id, title: Fix.day.name, sets: sets, createdAt: startedAt, updatedAt: startedAt)
    }
}
