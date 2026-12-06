import Foundation
@testable import PulseWatchLink
import Testing

private func set(
    load: WatchLoadKind = .external, tracksDuration: Bool = false, weightKg: Double? = 70, reps: Int? = 5, durationSeconds: Int? = nil,
    incrementKg: Double = 2.5, lastWeightKg: Double? = nil, lastReps: Int? = nil, lastDurationSeconds: Int? = nil
) -> WatchSet {
    WatchSet(
        setID: UUID(), exerciseName: "Développé couché", number: 2, count: 4, kind: .working, load: load, tracksDuration: tracksDuration,
        weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, isEdited: false, incrementKg: incrementKg,
        lastWeightKg: lastWeightKg, lastReps: lastReps, lastDurationSeconds: lastDurationSeconds
    )
}

@Suite struct WatchCrownStepperTests {
    @Test func weightStepsByTheExerciseIncrement() {
        #expect(WatchCrownStepper.step(.weight, from: 70, steps: 1, in: set(incrementKg: 2.5)) == 72.5)
        #expect(WatchCrownStepper.step(.weight, from: 70, steps: -2, in: set(incrementKg: 2.5)) == 65)
        #expect(WatchCrownStepper.step(.weight, from: 20, steps: 1, in: set(incrementKg: 1.25)) == 21.25)
    }

    @Test func weightNeverGoesBelowZero() {
        #expect(WatchCrownStepper.step(.weight, from: 1, steps: -5, in: set(incrementKg: 2.5)) == 0)
        #expect(WatchCrownStepper.step(.weight, from: 0, steps: -1, in: set()) == 0)
    }

    @Test func weightStepsInPoundsAndComesBackInKilograms() {
        // 2,5 kg font 5,5 lb : le pas se lit tel que le moteur l'ajoute.
        let up = WatchCrownStepper.step(.weight, from: 61.2349, steps: 1, in: set(incrementKg: 2.5), unit: .lb)
        #expect(abs(up * 2.204_622_621_848_776 - 140.5) < 0.001)
        let down = WatchCrownStepper.step(.weight, from: 61.2349, steps: -1, in: set(incrementKg: 2.5), unit: .lb)
        #expect(abs(down * 2.204_622_621_848_776 - 129.5) < 0.001)
        #expect(WatchCrownStepper.step(.weight, from: 1, steps: -3, in: set(incrementKg: 2.5), unit: .lb) == 0)
        // Un petit incrément reste au moins au quart de livre.
        let tiny = WatchCrownStepper.step(.weight, from: 0, steps: 1, in: set(incrementKg: 0.01), unit: .lb)
        #expect(abs(tiny * 2.204_622_621_848_776 - 0.25) < 0.001)
    }

    @Test func repsStayBetweenOneAndAHundred() {
        #expect(WatchCrownStepper.step(.reps, from: 5, steps: 1, in: set()) == 6)
        #expect(WatchCrownStepper.step(.reps, from: 1, steps: -3, in: set()) == 1)
        #expect(WatchCrownStepper.step(.reps, from: 99, steps: 5, in: set()) == 100)
    }

    @Test func durationStepsByFiveSecondsUpToTenMinutes() {
        let timed = set(tracksDuration: true, durationSeconds: 45)
        #expect(WatchCrownStepper.step(.duration, from: 45, steps: 1, in: timed) == 50)
        #expect(WatchCrownStepper.step(.duration, from: 5, steps: -2, in: timed) == 5)
        #expect(WatchCrownStepper.step(.duration, from: 595, steps: 4, in: timed) == 600)
    }

    @Test func missingValueStartsFromTheLastValidatedSet() {
        let withHistory = set(weightKg: nil, reps: nil, lastWeightKg: 60, lastReps: 8)
        #expect(WatchCrownStepper.start(.weight, in: withHistory) == 60)
        #expect(WatchCrownStepper.start(.reps, in: withHistory) == 8)
        #expect(WatchCrownStepper.step(.weight, from: nil, steps: 1, in: withHistory) == 62.5)
        #expect(WatchCrownStepper.step(.reps, from: nil, steps: 1, in: withHistory) == 9)
        let timed = set(tracksDuration: true, weightKg: nil, reps: nil, lastDurationSeconds: 30)
        #expect(WatchCrownStepper.start(.duration, in: timed) == 30)
    }

    @Test func missingValueWithoutHistoryStartsFromZeroOrTheMinimum() {
        let fresh = set(weightKg: nil, reps: nil)
        #expect(WatchCrownStepper.start(.weight, in: fresh) == 0)
        #expect(WatchCrownStepper.start(.reps, in: fresh) == 1)
        #expect(WatchCrownStepper.start(.duration, in: fresh) == 5)
        #expect(WatchCrownStepper.step(.weight, from: nil, steps: 1, in: fresh) == 2.5)
        #expect(WatchCrownStepper.step(.reps, from: nil, steps: 1, in: fresh) == 2)
    }

    @Test func externalLoadWithoutWeightCannotValidate() {
        let external = set(load: .external)
        #expect(!WatchCrownStepper.canValidate(weightKg: nil, reps: 5, durationSeconds: nil, in: external))
        #expect(WatchCrownStepper.canValidate(weightKg: 70, reps: 5, durationSeconds: nil, in: external))
        #expect(!WatchCrownStepper.canValidate(weightKg: 70, reps: nil, durationSeconds: nil, in: external))
    }

    @Test func bodyweightWithoutAddedWeightCanValidate() {
        #expect(WatchCrownStepper.canValidate(weightKg: nil, reps: 8, durationSeconds: nil, in: set(load: .bodyweight)))
        #expect(WatchCrownStepper.canValidate(weightKg: nil, reps: 8, durationSeconds: nil, in: set(load: .assisted)))
    }

    @Test func timedSetNeedsADurationNotReps() {
        let timed = set(load: .bodyweight, tracksDuration: true)
        #expect(WatchCrownStepper.canValidate(weightKg: nil, reps: nil, durationSeconds: 45, in: timed))
        #expect(!WatchCrownStepper.canValidate(weightKg: nil, reps: 8, durationSeconds: nil, in: timed))
    }
}
