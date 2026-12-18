import Foundation
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing
@testable import TrainFeature

/// The detail screens pass (#319): numbered sets, the session → exercise progression link, the 1RM per past session and the
/// muscle page's done-first lists.

@MainActor @Test func setMarkersNumberTheNonWarmUpSets() {
    #expect(SessionDetailModel.setMarkers([.warmup, .working, .working, .drop, .failure]) == ["É", "1", "2", "3", "4"])
    #expect(SessionDetailModel.setMarkers([]).isEmpty)
}

@MainActor @Test func anExerciseOfTheSessionOpensOnItsProgression() async throws {
    let fixture = TrainFixture()
    let session = try await hevyPush(fixture)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    let sheet = model.exerciseSheet(for: .content(id: "bench-press-barbell"))
    #expect(sheet.tab == .progression)
}

@MainActor @Test func aPastSessionSaysItsEstimatedOneRepMax() {
    let line = ExerciseHistoryLine(id: UUID(), date: Date(timeIntervalSince1970: 0), setsText: "72,5 × 5 · 5", maxRPE: nil,
                                   tonnageKg: 1_087.5, hasRecord: false, oneRepMaxKg: 81.56)
    let spoken = TrainText.spokenHistoryLine(line, dateText: "26 octobre")
    #expect(spoken.contains("1RM estimé 81,6"))
    #expect(!spoken.contains("au total"))
}

@MainActor @Test func theMusclePageListsDoneExercisesFirst() async throws {
    let fixture = TrainFixture()
    let session = try await hevyPush(fixture)
    let model = MuscleDetailModel(environment: fixture.environment, muscle: .chest)
    await model.load()
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    let fly = ExerciseReference.content(id: "dumbbell-fly")
    #expect(model.lastDone[bench] == session.startedAt)
    #expect(Set(model.primaryExercises.prefix(2).map(\.reference)) == [bench, fly])
}

@MainActor @Test func lastDoneKeepsTheMostRecentSession() {
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    func session(_ day: Int) -> WorkoutSession {
        let date = TrainClock.date(month: 10, day: day, hour: 18)
        return WorkoutSession(startedAt: date, endedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Push",
                              sets: [WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .working,
                                                actualWeightKg: 80, actualReps: 5, completedAt: date)],
                              createdAt: date, updatedAt: date)
    }
    let dates = MuscleDetailModel.lastDone(in: [session(20), session(5), session(12)])
    #expect(dates[bench] == TrainClock.date(month: 10, day: 20, hour: 18))
}

@MainActor @Test func theFoldedSecondaryListSaysHowManyExercises() {
    #expect(MuscleDetailView.helpsText(5) == "Voir les 5 exercices où il aide")
    #expect(MuscleDetailView.helpsText(1) == "Voir l'exercice où il aide")
}
