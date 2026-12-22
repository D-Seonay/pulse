import Foundation
import OnboardingFeature
import PulseServices
import Testing

/// The onboarding funnel in usage statistics: started, each step reached, the Apple Health answer and the end, never a value
/// typed in the form.
@MainActor
struct OnboardingAnalyticsTests {
    private func model(_ analytics: RecordingAnalytics, scenario: HealthScenario = .goodNight) -> OnboardingModel {
        var environment = OnboardingFixture(scenario: scenario).environment
        environment.analytics = analytics
        return OnboardingModel(environment: environment)
    }

    @Test func aCompleteOnboardingReportsEachStepAndTheEnd() async {
        let analytics = RecordingAnalytics()
        let model = model(analytics)
        await OnboardingFixture.adoptRecommended(model)
        await model.finish()

        #expect(analytics.names == [
            "onboarding-started", "onboarding-step", "health-permission", "onboarding-step", "onboarding-step",
            "onboarding-step", "onboarding-step", "onboarding-step", "onboarding-completed"
        ])
        let steps = analytics.events.filter { $0.name == "onboarding-step" }.map { $0.data["step"] }
        #expect(steps == ["health", "profile", "goals", "constraints", "program", "calibration"].map { .string($0) })
        #expect(analytics.screens == ["/onboarding/welcome", "/onboarding/health", "/onboarding/profile", "/onboarding/goals",
                                      "/onboarding/constraints", "/onboarding/program", "/onboarding/calibration"])
        let health = analytics.events.first { $0.name == "health-permission" }
        #expect(health?.data == ["result": .string("requested"), "source": .string("onboarding")])
        let completed = analytics.events.last
        #expect(completed?.data == ["program": .string("template"), "morning_notification": .bool(true)])
    }

    @Test func skippingAppleHealthIsReported() async {
        let analytics = RecordingAnalytics()
        let model = model(analytics, scenario: .noData)
        await model.start()
        await model.begin()
        await model.skipHealth()

        let health = analytics.events.first { $0.name == "health-permission" }
        #expect(health?.data == ["result": .string("skipped"), "source": .string("onboarding")])
    }

    /// Nothing typed in the form (first name, height, weight, birth date) ever reaches an event.
    @Test func noProfileValueLeavesInAnEvent() async {
        let analytics = RecordingAnalytics()
        let model = model(analytics)
        await model.start()
        model.profile.firstName = "Léa"
        await OnboardingFixture.adoptRecommended(model)
        await model.finish()

        let values = analytics.events.flatMap { $0.data.values }
        #expect(!values.contains(.string("Léa")))
        let keys = Set(analytics.events.flatMap { $0.data.keys })
        #expect(keys.isSubset(of: ["step", "result", "source", "program", "morning_notification"]))
    }
}
