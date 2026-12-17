import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseLocaleTesting
import PulseRecoveryEngine
import PulseServices
import Testing

/// What an exercise card and the RPE picker write (issue #319).
@Suite struct LiveExerciseCardTextTests {
    // MARK: Day note

    @Test func theDayNoteDropsTheExerciseNameAlreadyAboveIt() {
        let name = "Développé couché à la barre"
        #expect(LiveExerciseCard.dayNoteText("\(name) : +2,5 kg sur 1 série, 12 répétitions atteintes la dernière fois",
                                             exercise: name)
                == "+2,5 kg sur 1 série, 12 répétitions atteintes la dernière fois")
        #expect(LiveExerciseCard.dayNoteText("Tractions : assistance à 0, 8 répétitions atteintes la dernière fois",
                                             exercise: "Tractions")
                == "Assistance à 0, 8 répétitions atteintes la dernière fois")
        // English puts the colon right after the name.
        #expect(LiveExerciseCard.dayNoteText("Bench press: +5 lb on 1 set", exercise: "Bench press") == "+5 lb on 1 set")
    }

    @Test func aDayNoteThatDoesNotStartWithTheNameStaysAsIs() {
        #expect(LiveExerciseCard.dayNoteText("Repos 1:45", exercise: "Dips") == "Repos 1:45")
        #expect(LiveExerciseCard.dayNoteText("Même charge, une série en moins", exercise: "Dips")
                == "Même charge, une série en moins")
        // A name that is only the start of a word in the text is not removed.
        #expect(LiveExerciseCard.dayNoteText("Dipsomanie : rien", exercise: "Dips") == "Dipsomanie : rien")
        #expect(LiveExerciseCard.dayNoteText("Dips : ", exercise: "Dips") == "Dips : ")
    }

    // MARK: Ring

    @Test func theRingShowsDoneOverTotal() {
        #expect(ExerciseProgressRing.countText(done: 0, total: 3) == "0/3")
        #expect(ExerciseProgressRing.countText(done: 2, total: 3) == "2/3")
        #expect(ExerciseProgressRing.countText(done: 10, total: 12) == "10/12")
    }

    // MARK: Full-screen rest

    /// The full-screen rest writes the next set's values apart, large.
    @Test func nextSetPlannedValuesStandAlone() {
        let bench = LiveExercise(
            exercise: .content(id: "bench-press-barbell"), name: "Développé couché", loadKind: .external, tracksDuration: false,
            isBarbell: true, incrementKg: 2.5, restSeconds: 120,
            sets: [LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: nil),
                   LiveSet(proposed: ProposedSet(weightKg: 72.5, reps: 5), previous: nil)])
        let plank = LiveExercise(
            exercise: .content(id: "plank"), name: "Gainage", loadKind: .bodyweight, tracksDuration: true, isBarbell: false,
            incrementKg: 2.5, restSeconds: 60, sets: [LiveSet(proposed: ProposedSet(durationSeconds: 45), previous: nil)])
        var live = LiveSession(title: "Push", startedAt: LiveClock.date("2026-11-02T08:00"),
                               lastActionAt: LiveClock.date("2026-11-02T08:00"), exercises: [bench, plank])
        live.exercises[0].sets[0].completedAt = LiveClock.date("2026-11-02T08:10")
        #expect(RestBanner.nextSetTitle(in: live) == "Développé couché, série 2")
        #expect(RestBanner.nextSetPlannedText(in: live) == "72,5 kg × 5")
        live.exercises[0].sets[1].completedAt = LiveClock.date("2026-11-02T08:15")
        #expect(RestBanner.nextSetPlannedText(in: live) == "0:45")
        live.exercises[1].sets[0].completedAt = LiveClock.date("2026-11-02T08:20")
        #expect(RestBanner.nextSetPlannedText(in: live) == nil)
    }

    // MARK: RPE

    @Test func theRPEPickerSaysTheRepsInReserve() {
        #expect(RPEPicker.reserveText(for: 10) == "10 : plus aucune répétition possible")
        #expect(RPEPicker.reserveText(for: 9.5) == "9,5 : peut-être une répétition de plus")
        #expect(RPEPicker.reserveText(for: 9) == "9 : encore 1 répétition en réserve")
        #expect(RPEPicker.reserveText(for: 8) == "8 : encore 2 répétitions en réserve")
        #expect(RPEPicker.reserveText(for: 7.5) == "7,5 : encore 2 à 3 répétitions en réserve")
        #expect(RPEPicker.reserveText(for: 6) == "6 : encore 4 répétitions en réserve")
    }

    @Test func withoutAChoiceTheRPEPickerShowsTheWholeScale() {
        #expect(RPEPicker.reserveText(for: nil)
                == "Répétitions encore possibles : 10 = aucune, 9 = 1, 8 = 2, 7 = 3, 6 = 4")
    }
}
