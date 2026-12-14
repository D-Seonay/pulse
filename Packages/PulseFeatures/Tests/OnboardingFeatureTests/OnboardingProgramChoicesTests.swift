import Foundation
@testable import OnboardingFeature
import PulseDomain
import Testing

/// L'écran du programme : le recommandé seul en tête, puis les modèles rangés selon les séances par semaine demandées, chacun
/// avec la semaine que son adoption donnera.
@MainActor
struct OnboardingProgramChoicesTests {
    /// Mène le parcours jusqu'à l'écran du programme, sans Apple Santé.
    private func modelAtProgram(focus: Double = 0.5, days: Int = 3) async -> OnboardingModel {
        let model = OnboardingFixture().makeModel()
        await model.start()
        await model.begin()
        await model.skipHealth()
        await model.continueFromProfile()
        model.profile.focus = focus
        model.profile.trainingDaysPerWeek = days
        await model.continueFromGoals()
        await model.continueFromConstraints()
        return model
    }

    @Test func theRecommendedProgramStandsAloneWithItsWeek() async throws {
        let model = await modelAtProgram()
        let recommended = try #require(model.programChoices.recommended)
        #expect(recommended.template.id == "full-body")
        #expect(recommended.plan.strength == 2 && recommended.plan.runs == 1)
        #expect(!model.programChoices.fitting.contains { $0.id == "full-body" })
        #expect(!model.programChoices.larger.contains { $0.id == "full-body" })
    }

    @Test func programsWithinTheRequestedSessionsComeBeforeLargerOnes() async {
        let choices = await modelAtProgram().programChoices
        #expect(choices.fitting.map(\.id) == ["ppl-3", "upper-lower"])
        #expect(choices.larger.map(\.id) == ["ppl-6", "runner-strength", "hyrox"])
        #expect(choices.fitting.allSatisfy { $0.plan.sessions <= 3 })
        #expect(choices.larger.allSatisfy { $0.plan.sessions > 3 })
    }

    @Test func aSixSessionRequestLeavesNoLargerProgram() async {
        let choices = await modelAtProgram(days: 6).programChoices
        #expect(choices.larger.isEmpty)
        #expect(choices.fitting.count == 5)
    }

    @Test func aChoiceCountsTheSessionsItsWeekReallyHolds() async throws {
        let choices = await modelAtProgram().programChoices
        let split = try #require(choices.fitting.first { $0.id == "upper-lower" })
        #expect(split.plan.strength == 2 && split.plan.runs == 1 && split.plan.sessions == 3)
        let six = try #require(choices.larger.first { $0.id == "ppl-6" })
        #expect(six.plan.strength == 6 && six.plan.runs == 0)
    }

    // MARK: - Textes

    @Test func theWeekSummaryNamesBothKindsOfSession() {
        #expect(OnboardingCopy.weekSummary(strength: 2, runs: 1) == "2 séances de musculation et 1 sortie")
        #expect(OnboardingCopy.weekSummary(strength: 1, runs: 3) == "1 séance de musculation et 3 sorties")
    }

    @Test func theWeekSummaryLeavesOutAnEmptyKind() {
        #expect(OnboardingCopy.weekSummary(strength: 3, runs: 0) == "3 séances de musculation")
        #expect(OnboardingCopy.weekSummary(strength: 0, runs: 2) == "2 sorties")
    }

    @Test func aWeekWithoutRoomSaysSo() {
        #expect(OnboardingCopy.weekSummary(strength: 0, runs: 0) == "Aucune séance placée")
    }

    @Test func theGroupTitlesFollowTheRequestedSessions() {
        #expect(OnboardingCopy.fittingProgramsTitle(sessions: 3) == "Dans tes 3 séances par semaine")
        #expect(OnboardingCopy.largerProgramsTitle == "Demandent plus de séances")
    }

    @Test func theButtonNamesTheProgramItAdopts() {
        #expect(OnboardingCopy.adoptTitle(programName: "Full Body") == "Adopter Full Body")
    }
}
