import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Quand les astuces de la séance deviennent éligibles (issue #100). TipKit ne fait que les montrer une fois.
@Suite struct LiveSessionTipsTests {
    /// Une séance de trois séries, dont `done` validées.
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

    /// Le balayage se montre à la deuxième série : une série validée, une autre encore à faire.
    @Test func swipeTipWaitsForTheSecondSet() {
        #expect(!LiveSessionTipRules.swipeSet(in: session(done: 0)))
        #expect(LiveSessionTipRules.swipeSet(in: session(done: 1)))
        #expect(LiveSessionTipRules.swipeSet(in: session(done: 2)))
        #expect(!LiveSessionTipRules.swipeSet(in: session(done: 3)))
    }

    /// La Live Activity : pendant une vraie séance, Live Activities permises, une série validée et une autre à faire.
    @Test func liveActivityTipNeedsARunningActivity() {
        #expect(LiveSessionTipRules.liveActivity(in: session(done: 1), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 0), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 3), activitiesEnabled: true))
        #expect(!LiveSessionTipRules.liveActivity(in: session(done: 1), activitiesEnabled: false))
        let past = session(done: 1, pastEndedAt: LiveClock.date("2026-11-02T09:00"))
        #expect(!LiveSessionTipRules.liveActivity(in: past, activitiesEnabled: true))
    }

    /// Les astuces que « Revoir les astuces » remet en jeu.
    @Test func everyLiveTipCanBeReviewed() {
        #expect(LiveSessionTips.all.map(\.id) == ["pulse.tip.swipeSet", "pulse.tip.liveActivity"])
    }
}
