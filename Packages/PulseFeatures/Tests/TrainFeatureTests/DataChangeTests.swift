import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// Counts the calls of `onDataChanged`, the callback that the app root plugs into the re-read of its tabs (#207).
@MainActor
final class ChangeCounter {
    private(set) var calls = 0

    /// The environment of `fixture`, with the callback counted.
    func environment(of fixture: TrainFixture) -> TrainEnvironment {
        var environment = fixture.environment
        environment.onDataChanged = { [self] in calls += 1 }
        return environment
    }
}

/// A records repository that refuses everything: the recomputation fails.
private struct UnwritableRecords: PersonalRecordRepository {
    struct Failure: Error {}

    func records(for exercise: ExerciseReference?) async throws -> [PersonalRecord] { throw Failure() }
    func save(_ record: PersonalRecord) async throws { throw Failure() }
    func delete(id: UUID) async throws { throw Failure() }
    func replaceAll(with records: [PersonalRecord]) async throws { throw Failure() }
    func replace(with records: [PersonalRecord], for exercises: Set<ExerciseReference>) async throws { throw Failure() }
}

@MainActor
struct DataChangeTests {
    private let fixture = TrainFixture()
    private let changes = ChangeCounter()

    @Test func deletingASessionTellsTheOtherTabs() async throws {
        let session = try await fixture.log(on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
        let model = SessionDetailModel(environment: changes.environment(of: fixture), sessionID: session.id)
        await model.load()
        #expect(changes.calls == 0, "Lire une séance ne change rien")

        try await model.delete()
        #expect(changes.calls == 1)
    }

    @Test func correctingASessionTellsTheOtherTabs() async throws {
        let session = try await fixture.log(on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
        let model = SessionDetailModel(environment: changes.environment(of: fixture), sessionID: session.id)
        await model.load()
        var correction = try #require(model.correction())
        correction.sets[0].weightKg = 70
        try await model.save(correction)
        #expect(changes.calls == 1)
    }

    @Test func aHevyImportTellsTheOtherTabs() async {
        let model = HevyImportModel(environment: changes.environment(of: fixture))
        await model.read(Data(HevyFixtures.csv.utf8))
        model.choose(.content(id: "triceps-pushdown-cable"), for: "Extension Triceps Poulie Haute")
        #expect(changes.calls == 0, "Lire le fichier n'importe rien")

        await model.start()
        guard case .done = model.step else {
            Issue.record("import non terminé")
            return
        }
        #expect(changes.calls == 1)
    }

    /// The load type of a custom exercise changes what its sets are worth: the records are recomputed, and the tabs that
    /// show them re-read (#208).
    @Test func changingTheLoadKindOfACustomExerciseRecomputesItsRecords() async throws {
        let exercise = userExercise(name: "Tractions machine")
        try await fixture.store(exercise)
        let reference = ExerciseReference.user(id: exercise.id)
        try await fixture.log(reference, on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 5)])
        try await fixture.log(reference, on: TrainClock.date(day: 2, hour: 8), sets: [LoggedSet(weightKg: 40, reps: 5)])
        _ = try await fixture.environment.records.recomputeAll()
        let before = try await recordSets(of: reference)
        #expect(!before.isEmpty)

        let untouched = CustomExerciseModel(environment: changes.environment(of: fixture), draft: nil, editing: exercise)
        untouched.restSeconds = 150
        let renamed = try await untouched.save()
        #expect(changes.calls == 0, "Sans changement du type de charge, rien à recalculer")
        #expect(try await recordSets(of: reference) == before)

        // From external load to assistance: 40 kg of help is better than 60.
        let model = CustomExerciseModel(environment: changes.environment(of: fixture), draft: nil, editing: renamed)
        model.loadKind = .assisted
        _ = try await model.save()
        #expect(changes.calls == 1)
        #expect(try await recordSets(of: reference) != before, "Les records suivent le nouveau type de charge")
    }

    /// The exercise is saved even if the records recomputation fails: the tabs re-read anyway.
    @Test func aFailedRecomputeStillTellsTheOtherTabs() async throws {
        let exercise = userExercise(name: "Tractions machine")
        try await fixture.store(exercise)
        var environment = changes.environment(of: fixture)
        environment.records = RecordsService(workouts: environment.workouts, records: UnwritableRecords(),
                                             userExercises: environment.userExercises, library: environment.library,
                                             now: environment.now)
        let model = CustomExerciseModel(environment: environment, draft: nil, editing: exercise)
        model.loadKind = .assisted
        await #expect(throws: UnwritableRecords.Failure.self) { _ = try await model.save() }
        #expect(try await environment.userExercises.all(includeArchived: true).first?.loadKind == .assisted)
        #expect(changes.calls == 1)
    }

    /// The sets that hold a record of the exercise, by record type.
    private func recordSets(of reference: ExerciseReference) async throws -> [String] {
        try await fixture.environment.personalRecords.records(for: reference)
            .map { "\($0.kind) \($0.value) \($0.setID?.uuidString ?? "-")" }
            .sorted()
    }
}
