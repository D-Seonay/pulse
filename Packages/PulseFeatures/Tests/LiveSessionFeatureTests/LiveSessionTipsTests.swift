import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// When the session tips become eligible (issue #100). TipKit only shows them once.
@Suite struct LiveSessionTipsTests {
    /// A session of three sets, `done` of them validated.
    private func session(done: Int, pastEndedAt: Date? = nil) -> LiveSession {
        let validatedAt = LiveClock.date("2026-11-02T08:10")
        let sets = (0..<3).map { index in
            LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), weightKg: 70, reps: 5,
                    completedAt: index < done ? validatedAt : nil)
        }
        let bench = LiveExercise(
            exercise: .content(id: "bench-press-barbell"), name: "Développé couché", loadKind: .external, tracksDuration: false,
            isBarbell: true, incrementKg: 2.5, restSeconds: 120, sets: sets)
        return LiveSession(title: "Push", startedAt: LiveClock.date("2026-11-02T08:00"),
                           lastActionAt: LiveClock.date("2026-11-02T08:00"), exercises: [bench], pastEndedAt: pastEndedAt)
    }

    /// The swipe shows at the second set: one set validated, another still to do.
    @Test func swipeTipWaitsForTheSecondSet() {
        #expect(!LiveSessionTipRules.swipeSet(in: session(done: 0)))
        #expect(LiveSessionTipRules.swipeSet(in: session(done: 1)))
        #expect(LiveSessionTipRules.swipeSet(in: session(done: 2)))
        #expect(!LiveSessionTipRules.swipeSet(in: session(done: 3)))
    }

    /// The Live Activity: during a real session, Live Activities allowed, one set validated and another to do.
    @Test func liveActivityTipNeedsARunningActivity() {
        #expect(LiveSessionTipRules.liveActivity(in: session(done: 1), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 0), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 3), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 1), activitiesEnabled: false))
        let past = session(done: 1, pastEndedAt: LiveClock.date("2026-11-02T09:00"))
        #expect(!LiveSessionTipRules.liveActivity(in: past, activitiesEnabled: true))
    }

    /// The Live Activity tip waits for a real saved session, finished or abandoned with sets; an entry after the fact, without
    /// a Live Activity, does not count, nor does an abandon with no set, which writes nothing.
    @Test func onlyARealSavedSessionCountsForTheLiveActivityTip() {
        #expect(LiveSessionTipRules.countsAsSavedSession(setCount: 3, isPastEntry: false))
        #expect(!LiveSessionTipRules.countsAsSavedSession(setCount: 0, isPastEntry: false))
        #expect(!LiveSessionTipRules.countsAsSavedSession(setCount: 3, isPastEntry: true))
    }

    /// The gesture done closes the tip that explains it: the swipe of a set, « Valider » on the Live Activity.
    @Test func eachGestureClosesItsOwnTip() {
        #expect(LiveSessionTips.tip(for: .swipeSet).id == "pulse.tip.swipeSet")
        #expect(LiveSessionTips.tip(for: .validateFromActivity).id == "pulse.tip.liveActivity")
    }

    /// The tips that « Revoir les astuces » puts back in play.
    @Test func everyLiveTipCanBeReviewed() {
        #expect(LiveSessionTips.all.map(\.id) == ["pulse.tip.swipeSet", "pulse.tip.liveActivity"])
    }
}
