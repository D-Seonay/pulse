@testable import OnboardingFeature
import PulseDomain
import Testing

/// L'écran des objectifs coupé en deux : l'équilibre et les séances d'abord, puis repos, matériel et douleurs.
@MainActor
struct OnboardingConstraintsStepTests {
    private func modelAtGoals(focus: Double = 0.5) async -> OnboardingModel {
        let model = OnboardingFixture().makeModel()
        await model.start()
        await model.begin()
        await model.skipHealth()
        await model.continueFromProfile()
        model.profile.focus = focus
        return model
    }

    @Test func theConstraintsScreenSitsBetweenGoalsAndProgram() {
        #expect(OnboardingStep.allCases == [.welcome, .health, .profile, .goals, .constraints, .program, .calibration])
    }

    @Test func goalsLeadToTheConstraints() async {
        let model = await modelAtGoals()
        await model.continueFromGoals()
        #expect(model.step == .constraints)
    }

    @Test func constraintsLeadToTheProgramWithItsRecommendation() async {
        let model = await modelAtGoals()
        await model.continueFromGoals()
        await model.continueFromConstraints()
        #expect(model.step == .program)
        #expect(model.recommendedTemplateID == "full-body")
        #expect(model.selectedTemplateID == "full-body")
    }

    @Test func goingBackFromTheProgramReturnsToTheConstraints() async {
        let model = await modelAtGoals()
        await model.continueFromGoals()
        await model.continueFromConstraints()
        model.goBack()
        #expect(model.step == .constraints)
        model.goBack()
        #expect(model.step == .goals)
    }

    @Test func theRunningLevelIsAskedOnlyWhenTheWeekHoldsRuns() async {
        let hybrid = await modelAtGoals(focus: 0.5)
        #expect(hybrid.requestedRuns > 0 && hybrid.asksRunningLevel)
        let strengthOnly = await modelAtGoals(focus: 0)
        #expect(strengthOnly.requestedRuns == 0 && !strengthOnly.asksRunningLevel)
    }
}
