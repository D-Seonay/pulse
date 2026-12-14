import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

private let day: TimeInterval = 86_400
private let bench = ExerciseReference.content(id: "bench-press-barbell")
private let squat = ExerciseReference.content(id: "back-squat-barbell")
private let custom = ExerciseReference.user(id: UUID())

private func session(_ offset: Double, _ exercises: [ExerciseReference], status: SessionStatus = .completed,
                     type: SetType = .working) -> WorkoutSession {
    var session = Sample.session(startedAt: Fixed.t0.addingTimeInterval(offset * day), status: status, sets: 0)
    session.sets = exercises.enumerated().map { Sample.set(order: $0.offset, exercise: $0.element, type: type) }
    return session
}

/// La lecture limitée à des exercices (#214) rend exactement la lecture entière filtrée : mêmes séances, entières, dans le
/// même ordre. Séance à plusieurs exercices, exercice perso, séance en cours, échauffements seuls, séance supprimée, séance
/// sans série, course Pulse, séance importée d'Apple Santé et bornes de dates comprises.
@Test func sessionsContainingExercisesAreTheFilteredSessions() async throws {
    let repo = SwiftDataWorkoutRepository(modelContainer: try TestContainer.make())
    let deleted = session(5, [bench])
    var imported = Sample.importedRun(startedAt: Fixed.t0.addingTimeInterval(6 * day))
    imported.healthKitUUID = UUID().uuidString
    let seeded = [
        session(0, [bench, bench, squat]), session(0, [squat], status: .abandoned), session(1, [custom, bench]),
        session(2, [squat]), session(3, [bench], status: .inProgress), session(4, [bench], type: .warmup), deleted,
        session(7, []), Sample.pulseRun(startedAt: Fixed.t0.addingTimeInterval(8 * day)), imported, session(9, [custom])
    ]
    for session in seeded { try await repo.save(session) }
    try await repo.delete(id: deleted.id)

    let windows = [(Date.distantPast, Date.distantFuture), (Fixed.t0, Fixed.t0.addingTimeInterval(3 * day)),
                   (Fixed.t0.addingTimeInterval(day), Fixed.t0.addingTimeInterval(9 * day)), (Fixed.t0, Fixed.t0)]
    let scopes: [Set<ExerciseReference>] = [[bench], [squat], [custom], [bench, custom], [bench, squat, custom], [],
                                            [.content(id: "inconnu")], [.content(id: "")]]
    for (from, to) in windows {
        let all = try await repo.sessions(from: from, to: to)
        for exercises in scopes {
            let expected = all.filter { session in session.sets.contains { exercises.contains($0.exercise) } }
            #expect(try await repo.sessions(containing: exercises, from: from, to: to) == expected)
        }
    }
    let benchSessions = try await repo.sessions(containing: [bench], from: .distantPast, to: .distantFuture)
    #expect(benchSessions.count == 4 && benchSessions.first?.sets.count == 3)
}

/// Le début de l'historique d'avant une date, sans une séance : le même que sur les en-têtes lus un à un.
@Test func oldestRecordedStartHonoursTheLimitAndTheExclusion() async throws {
    let repo = SwiftDataWorkoutRepository(modelContainer: try TestContainer.make())
    #expect(try await repo.oldestRecordedStart(before: .distantFuture, excluding: nil) == nil)
    var imported = Sample.importedRun(startedAt: Fixed.t0.addingTimeInterval(-9 * day))
    imported.healthKitUUID = UUID().uuidString
    let first = session(0, [bench])
    let second = session(2, [squat])
    let deleted = session(-3, [bench])
    for session in [imported, first, second, deleted, session(4, [bench])] { try await repo.save(session) }
    try await repo.delete(id: deleted.id)

    let limits = [Date.distantFuture, Fixed.t0, Fixed.t0.addingTimeInterval(day), Fixed.t0.addingTimeInterval(3 * day), .distantPast]
    for limit in limits {
        for excluded in [nil, first.id, second.id, UUID()] {
            let expected = try await repo.sessionHeaders(from: .distantPast, to: limit)
                .filter { $0.source != .appleHealth && $0.id != excluded }.map(\.startedAt).min()
            #expect(try await repo.oldestRecordedStart(before: limit, excluding: excluded) == expected)
        }
    }
    #expect(try await repo.oldestRecordedStart(before: .distantFuture, excluding: nil) == first.startedAt)
    #expect(try await repo.oldestRecordedStart(before: .distantFuture, excluding: first.id) == second.startedAt)
    #expect(try await repo.oldestRecordedStart() == first.startedAt)
}

/// Le remplacement limité à des exercices ne touche pas aux records des autres.
@Test func replacingTheRecordsOfSomeExercisesLeavesTheOthersAlone() async throws {
    let repo = SwiftDataPersonalRecordRepository(modelContainer: try TestContainer.make())
    let (setA, setB, setC) = (UUID(), UUID(), UUID())
    func record(_ exercise: ExerciseReference, set: UUID, kind: RecordKind, value: Double) -> PersonalRecord {
        PersonalRecord(exercise: exercise, exerciseName: "Exercice", kind: kind, value: value, date: Fixed.t0, sessionID: UUID(),
                       setID: set, createdAt: Fixed.t1, updatedAt: Fixed.t2)
    }
    let kept = record(bench, set: setA, kind: .maxWeight, value: 70)
    let retired = record(bench, set: setA, kind: .estimatedOneRepMax, value: 90)
    let other = record(squat, set: setB, kind: .maxWeight, value: 120)
    for original in [kept, retired, other] { try await repo.save(original) }

    // Le record du squat passé ici n'est pas de ces exercices : il est ignoré.
    try await repo.replace(with: [record(bench, set: setA, kind: .maxWeight, value: 75),
                                  record(bench, set: setC, kind: .maxWeight, value: 80),
                                  record(squat, set: setC, kind: .maxWeight, value: 200)], for: [bench])
    let bench = try await repo.records(for: bench)
    #expect(bench.count == 2 && bench.first { $0.setID == setA }?.id == kept.id && bench.first { $0.setID == setA }?.value == 75)
    #expect(try await repo.records(for: squat) == [try #require(try await repo.records(for: squat).first)])
    #expect(try await repo.records(for: squat).map(\.id) == [other.id])
    #expect(try await repo.records(for: squat).first?.value == 120)
    try await repo.replace(with: [], for: [])
    #expect(try await repo.records(for: nil).count == 3)
}
