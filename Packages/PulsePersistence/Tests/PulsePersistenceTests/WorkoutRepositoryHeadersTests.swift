import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

private let day: TimeInterval = 86_400

/// The « en-têtes » read (#214) returns the same sessions as the full read, in the same order, without their sets: Pulse sessions,
/// Pulse run with its local cardio summary, session imported from Apple Health, deleted session and bounds included.
@Test func sessionHeadersAreTheSessionsWithoutTheirSets() async throws {
    let repo = SwiftDataWorkoutRepository(modelContainer: try TestContainer.make())
    var strength = Sample.session(startedAt: Fixed.t0, sets: 6)
    strength.note = "Bonne séance"
    strength.exerciseNotes = [ExerciseNote(exercise: .content(id: "bench-press-barbell"), text: "Coudes serrés")]
    var run = Sample.session(startedAt: Fixed.t0.addingTimeInterval(day), sets: 0)
    run.kind = .run
    run.distanceMeters = 8_200
    run.averageHeartRate = 152
    run.estimatedRPE = 6
    var imported = Sample.session(startedAt: Fixed.t0.addingTimeInterval(2 * day), sets: 0)
    imported.source = .appleHealth
    imported.kind = .ride
    imported.healthKitUUID = UUID().uuidString
    let sameStart = Sample.session(startedAt: Fixed.t0, status: .abandoned, sets: 2)
    let deleted = Sample.session(startedAt: Fixed.t0.addingTimeInterval(3 * day), sets: 3)
    let outside = Sample.session(startedAt: Fixed.t0.addingTimeInterval(9 * day), sets: 3)
    for session in [strength, run, imported, sameStart, deleted, outside] { try await repo.save(session) }
    try await repo.delete(id: deleted.id)

    for (from, to) in [(Date.distantPast, Date.distantFuture), (Fixed.t0, Fixed.t0.addingTimeInterval(9 * day)),
                       (Fixed.t0.addingTimeInterval(day), Fixed.t0.addingTimeInterval(2 * day))] {
        let full = try await repo.sessions(from: from, to: to)
        let headers = try await repo.sessionHeaders(from: from, to: to)
        #expect(headers == full.map(\.header))
        #expect(headers.allSatisfy { $0.sets.isEmpty })
    }
    let all = try await repo.sessionHeaders(from: .distantPast, to: .distantFuture)
    #expect(all.count == 5 && all.contains { $0.id == run.id && $0.averageHeartRate == 152 && $0.estimatedRPE == 6 })
    #expect(try await repo.sessions(from: .distantPast, to: .distantFuture).contains { !$0.sets.isEmpty })
}
