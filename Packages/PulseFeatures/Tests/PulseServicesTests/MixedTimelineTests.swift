import Foundation
import PulseDomain
@testable import PulseServices
import Testing

@Suite("Mixed timeline")
struct MixedTimelineTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
        MixedStep(exerciseID: "sled-push", target: .meters(50), loadKg: 100)
    ])

    private func draft(ends: [Double] = [], pauses: [RunPause] = []) -> MixedDraft {
        MixedDraft(sessionID: UUID(), title: "Hyrox", circuit: circuit, startedAt: start, pauses: pauses, stepEnds: ends,
                   updatedAt: start)
    }

    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    @Test func splitsAreDifferencesOfStepEnds() {
        let progress = MixedTimeline.progress(of: draft(ends: [300, 420]), at: at(500))
        #expect(progress.splits.map(\.seconds) == [300, 120])
        #expect(progress.currentIndex == 2)
        #expect(progress.currentStepSeconds == 80)
        #expect(progress.totalSeconds == 500)
    }

    @Test func stepEndsCloserThanTwoSecondsAreIgnored() {
        let base = draft(ends: [300])
        #expect(MixedTimeline.advancing(base, at: at(301.5)) == nil)
        #expect(MixedTimeline.advancing(base, at: at(302))?.stepEnds == [300, 302])
        #expect(MixedTimeline.advancing(draft(), at: at(1.5)) == nil)
        #expect(MixedTimeline.advancing(draft(), at: at(2))?.stepEnds == [2])
    }

    @Test func pauseIsExcludedFromTheStepItFallsIn() throws {
        let paused = draft(ends: [300], pauses: [RunPause(start: at(330), end: at(390))])
        let advanced = try #require(MixedTimeline.advancing(paused, at: at(480)))
        #expect(advanced.stepEnds == [300, 420])
        let progress = MixedTimeline.progress(of: advanced, at: at(500))
        #expect(progress.splits.map(\.seconds) == [300, 120])
        #expect(progress.totalSeconds == 440)
    }

    @Test func advancingWhilePausedIsRefused() {
        let paused = draft(ends: [100], pauses: [RunPause(start: at(150))])
        #expect(MixedTimeline.advancing(paused, at: at(200)) == nil)
        let progress = MixedTimeline.progress(of: paused, at: at(200))
        #expect(progress.totalSeconds == 150)
        #expect(progress.currentStepSeconds == 50)
    }

    @Test func undoRestoresThePreviousStep() throws {
        let undone = try #require(MixedTimeline.undoing(draft(ends: [300, 420])))
        let progress = MixedTimeline.progress(of: undone, at: at(500))
        #expect(progress.currentIndex == 1)
        #expect(progress.currentStepSeconds == 200)
        #expect(MixedTimeline.undoing(draft()) == nil)
    }

    @Test func lastStepEndFinishesTheCircuit() {
        let finished = draft(ends: [300, 420, 700, 800])
        let progress = MixedTimeline.progress(of: finished, at: at(900))
        #expect(progress.currentIndex == nil)
        #expect(progress.currentStepSeconds == 0)
        #expect(progress.splits.count == 4)
        #expect(MixedTimeline.advancing(finished, at: at(900)) == nil)
    }

    @Test func runAndStationSecondsSplitByRole() {
        let progress = MixedTimeline.progress(of: draft(ends: [300, 420, 700, 800]), at: at(900))
        #expect(progress.runSeconds == 300 + 280)
        #expect(progress.stationSeconds == 120 + 100)
    }

    @Test func recoveryFromDraftKeepsStepAndTotals() throws {
        let original = draft(ends: [300, 420], pauses: [RunPause(start: at(450), end: at(480))])
        let decoded = try JSONDecoder().decode(MixedDraft.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
        #expect(MixedTimeline.progress(of: decoded, at: at(600)) == MixedTimeline.progress(of: original, at: at(600)))
    }
}
