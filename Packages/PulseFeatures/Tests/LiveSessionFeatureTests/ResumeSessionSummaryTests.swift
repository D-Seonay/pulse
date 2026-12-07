import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Ce que le bandeau « Reprendre la séance » montre selon l'état de la séance : avancement, repos, série suivante, texte dit.
@Suite struct ResumeSessionSummaryTests {
    private let start = LiveClock.date("2026-11-02T08:00")

    /// Push : un échauffement et trois séries de développé couché, une série de gainage ; `done` séries de travail validées.
    private func session(done: Int = 0, rest: LiveRest? = nil) -> LiveSession {
        var benchSets = [LiveSet(setType: .warmup, proposed: ProposedSet(weightKg: 40, reps: 8)),
                         LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: nil),
                         LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: nil),
                         LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: nil)]
        for index in 0...done where index < benchSets.count { benchSets[index].completedAt = start }
        let bench = LiveExercise(exercise: .content(id: "bench-press-barbell"), name: "Développé couché", loadKind: .external,
                                 tracksDuration: false, isBarbell: true, incrementKg: 2.5, restSeconds: 120, sets: benchSets)
        let plank = LiveExercise(exercise: .content(id: "plank"), name: "Gainage", loadKind: .bodyweight, tracksDuration: true,
                                 isBarbell: false, incrementKg: 2.5, restSeconds: 60,
                                 sets: [LiveSet(proposed: ProposedSet(durationSeconds: 45), previous: nil)])
        return LiveSession(title: "Push", startedAt: start, lastActionAt: start, exercises: [bench, plank], rest: rest)
    }

    private func rest(endsIn seconds: TimeInterval, from now: Date) -> LiveRest {
        LiveRest(startedAt: now.addingTimeInterval(seconds - 120), endsAt: now.addingTimeInterval(seconds), exerciseID: UUID())
    }

    @Test func outsideARestItShowsTheDurationAndTheProgress() {
        let summary = ResumeSessionSummary(session: session(done: 2), now: start.addingTimeInterval(12 * 60 + 40))
        #expect(!summary.isResting)
        #expect(summary.title == "Push")
        #expect(summary.detailText == "12 min · 2 séries sur 4")
        #expect(summary.spokenValue == "Push, 12 minutes, 2 séries sur 4")
    }

    @Test func progressCountsWorkingSetsOnlyAndAgreesInNumber() {
        #expect(ResumeSessionSummary(session: session(done: 0), now: start).progressText == "0 série sur 4")
        #expect(ResumeSessionSummary(session: session(done: 1), now: start).progressText == "1 série sur 4")
        #expect(ResumeSessionSummary(session: session(done: 3), now: start).progressText == "3 séries sur 4")
    }

    @Test func aSessionWithoutWorkingSetsOnlyShowsItsDuration() {
        let empty = LiveSession(title: "Libre", startedAt: start, lastActionAt: start)
        let summary = ResumeSessionSummary(session: empty, now: start.addingTimeInterval(65 * 60))
        #expect(summary.progressText == nil)
        #expect(summary.detailText == "1 h 05")
        #expect(summary.nextSetLine == nil)
        // La première minute ne dit pas de durée.
        #expect(ResumeSessionSummary(session: empty, now: start.addingTimeInterval(20)).spokenValue == "Libre")
    }

    @Test func duringARestItShowsTheNextSetAndTheTimeLeft() {
        let now = start.addingTimeInterval(600)
        let resting = session(done: 2, rest: rest(endsIn: 47.2, from: now))
        let summary = ResumeSessionSummary(session: resting, now: now)
        #expect(summary.isResting)
        #expect(summary.restSecondsLeft == 48)
        #expect(abs(summary.restFraction - 47.2 / 120) < 0.001)
        // La série suivante du bandeau de repos de la séance en direct, sans ses valeurs prévues ; VoiceOver les garde.
        #expect(summary.nextSet == "Développé couché, série 4")
        #expect(RestBanner.nextSetText(in: resting) == "Développé couché, série 4 : 70 kg × 5")
        #expect(summary.nextSetLine == "Ensuite : Développé couché, série 4")
        #expect(summary.spokenValue == "Push, repos, 48 secondes, ensuite Développé couché, série 4 : 70 kilos, 5 répétitions")
    }

    @Test func aRestWhoseEndHasPassedIsNoLongerShown() {
        let now = start.addingTimeInterval(600)
        let ended = session(done: 2, rest: rest(endsIn: 0, from: now))
        let summary = ResumeSessionSummary(session: ended, now: now)
        #expect(!summary.isResting)
        #expect(summary.restSecondsLeft == 0)
        #expect(summary.detailText == "10 min · 2 séries sur 4")
    }

    @Test func aRestAfterTheLastSetOfAnExerciseNamesTheNextExercise() {
        let now = start.addingTimeInterval(600)
        let summary = ResumeSessionSummary(session: session(done: 3, rest: rest(endsIn: 30, from: now)), now: now)
        #expect(summary.nextSetLine == "Ensuite : Gainage, série 1")
    }
}
