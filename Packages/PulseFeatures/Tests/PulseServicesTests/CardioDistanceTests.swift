import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// The distance of a cardio set: entered in the live session, saved with the set, shown in « Précédent » and kept by a
/// correction.
struct CardioDistanceTests {
    private typealias Fix = LiveFixtures
    private let treadmill = ExerciseReference.content(id: "treadmill")
    private let metric = PulseUnits(measurementSystem: .metric)

    private func cardioSession() -> LiveSession {
        Fix.session(Fix.launch(Fix.day([Fix.exercise(treadmill, sets: 1, reps: 600...1_200)]), nil))
    }

    @Test func aDistanceIsSavedWithItsSet() {
        var session = cardioSession()
        let exercise = session.exercises[0]
        let set = exercise.sets[0]
        session.applyStructure(.setDistance(exercise: exercise.id, set: set.id, meters: 3_200), now: .t0)
        session.applyStructure(.setDistance(exercise: exercise.id, set: set.id, meters: -5), now: .t0)
        #expect(session.exercises[0].sets[0].distanceMeters == 3_200)
        session.applyStructure(.validate(exercise: exercise.id, set: set.id), now: .t1)
        let saved = session.workoutSession(status: .completed, endedAt: .t2, overallRPE: nil, note: nil, savedAt: .t2)
        #expect(saved.sets.map(\.distanceMeters) == [3_200])
        #expect(saved.sets.map(\.durationSeconds) == [600])
    }

    @Test func theLastDistanceShowsInPreviousAndLastTime() {
        let history = [Fix.done(treadmill, nil, nil, seconds: 1_200)].map { set -> WorkoutSet in
            var set = set
            set.distanceMeters = 3_200
            return set
        }
        PulseUnits.$scoped.withValue(metric) {
            #expect(LiveSessionText.previous(history[0], loadKind: .bodyweight, tracksDuration: true) == "20:00 \u{00B7} 3,2 km")
            #expect(LiveSessionText.lastTime(history, loadKind: .bodyweight, tracksDuration: true)
                == "Dernière fois 20:00 \u{00B7} 3,2 km")
            #expect(LiveSessionText.previousSpoken(history[0], loadKind: .bodyweight, tracksDuration: true)
                == "20 minutes, 3,2 kilomètres")
        }
    }

    @Test func distancesReadInTheAppUnit() {
        #expect(SetDistanceText.written(meters: 3_200, units: metric) == "3,2 km")
        #expect(SetDistanceText.spoken(meters: 1_000, units: metric) == "1 kilomètre")
        #expect(SetDistanceText.spoken(meters: 2_500, units: metric) == "2,5 kilomètres")
        #expect(SetDistanceText.written(meters: 1_609.344, units: PulseUnits(measurementSystem: .us)) == "1 mi")
    }

    @Test func aCorrectionKeepsAndEditsTheDistanceOfACardioSet() {
        var set = Fix.done(treadmill, nil, nil, seconds: 1_200)
        set.distanceMeters = 3_200
        let plank = Fix.done(Fix.plank, nil, nil, seconds: 45)
        let session = WorkoutSession(startedAt: .t0, kind: .strength, source: .pulse, status: .completed, title: "Cardio",
                                     sets: [set, plank], createdAt: .t0, updatedAt: .t0)
        var correction = SessionCorrection(session: session)
        #expect(correction.sets.map(\.tracksDistance) == [true, false])
        correction.sets[0].distanceMeters = 3_500
        let corrected = correction.applied(to: session, loadKind: { _ in .bodyweight }, now: .t1)
        #expect(corrected.sets.map(\.distanceMeters) == [3_500, nil])
    }
}
