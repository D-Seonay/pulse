import Foundation
@testable import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

/// The « Aujourd'hui » card of the first score: the planned session and what the score changes in it.
@MainActor
struct OnboardingTodayPreviewTests {
    private func recovery(adjustments: [SessionAdjustment] = []) -> DailyRecovery {
        DailyRecovery(day: OnboardingClock.now, score: 82, category: .normal, isEstimated: false, calibration: .ready,
                      adjustments: adjustments, createdAt: OnboardingClock.now, updatedAt: OnboardingClock.now)
    }

    private let push = RoutineDay(order: 0, name: "Push", kind: .strength)

    @Test func aPlannedSessionIsNamedWithNothingToLighten() {
        let preview = OnboardingCopy.todayPreview(plan: .strength(push), recovery: recovery())
        #expect(preview?.title == "Push")
        #expect(preview?.lines == ["Rien à alléger : la séance reste comme prévu."])
    }

    @Test func theScoreAdjustmentsAreListedUnderTheSession() {
        let adjustments = [SessionAdjustment(kind: .volume, reason: "Volume réduit de 19 à 15 séries", value: -4),
                           SessionAdjustment(kind: .rest, reason: "Repos rallongés de 45 secondes", value: 45)]
        let preview = OnboardingCopy.todayPreview(plan: .strength(push), recovery: recovery(adjustments: adjustments))
        #expect(preview?.lines == ["Volume réduit de 19 à 15 séries", "Repos rallongés de 45 secondes"])
    }

    @Test func aRestDayNamesTheNextSession() {
        let next = NextSession(day: push, weekday: .wednesday)
        let preview = OnboardingCopy.todayPreview(plan: .rest(next: next), recovery: recovery())
        #expect(preview?.title == "Repos aujourd'hui")
        #expect(preview?.lines == ["Prochaine séance : Push, mercredi."])
    }

    @Test func aRestDayWithoutANextSessionSaysNothingMore() {
        let preview = OnboardingCopy.todayPreview(plan: .rest(next: nil), recovery: recovery())
        #expect(preview?.title == "Repos aujourd'hui")
        #expect(preview?.lines.isEmpty == true)
    }

    @Test func withoutAProgramThereIsNoCard() {
        #expect(OnboardingCopy.todayPreview(plan: .noProgram, recovery: recovery()) == nil)
        #expect(OnboardingCopy.todayPreview(plan: nil, recovery: recovery()) == nil)
    }

    @Test func theFirstScoreKnowsWhatTheAdoptedProgramPlansToday() async {
        let model = OnboardingFixture().makeModel()
        await OnboardingFixture.adoptRecommended(model)
        // November 2, 2026 is a Monday: the recommended template places a strength session there.
        guard case .strength(let day) = model.todayPlan else {
            Issue.record("Une séance de musculation était attendue, pas \(String(describing: model.todayPlan))")
            return
        }
        #expect(!day.name.isEmpty)
    }

    @Test func goingBackFromTheScoreForgetsTheDayPlan() async {
        let model = OnboardingFixture().makeModel()
        await OnboardingFixture.adoptRecommended(model)
        model.goBack()
        #expect(model.todayPlan == nil)
    }
}
