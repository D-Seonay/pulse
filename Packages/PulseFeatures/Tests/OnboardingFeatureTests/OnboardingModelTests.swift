import CheckInFeature
import Foundation
import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

@MainActor
struct OnboardingModelTests {
    private let now = OnboardingClock.now

    private func scored(_ phase: CalibrationPhase) -> (DailyRecovery, BaselineSummary)? {
        if case .scored(let recovery, let baseline) = phase { (recovery, baseline) } else { nil }
    }

    @Test func startsAtWelcomeWithoutSavedStep() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        #expect(model.step == .welcome)
        #expect(!model.isFinished)
        #expect(model.profile.createdAt == now)
    }

    @Test func resumesAtSavedStepWithDraftProfile() async throws {
        let fixture = OnboardingFixture()
        try await fixture.profiles.save(UserProfile(firstName: "Léa", createdAt: now))
        fixture.stepStore.save(.goals)
        let model = fixture.makeModel()
        await model.start()
        #expect(model.step == .goals)
        #expect(model.profile.firstName == "Léa")
    }

    @Test func beginSavesTheStepAndTheDraft() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        model.profile.firstName = "Noé"
        await model.begin()
        #expect(model.step == .health)
        #expect(fixture.stepStore.load() == .health)
        #expect(try await fixture.profiles.load()?.firstName == "Noé")
    }

    /// L'ancienneté est facultative : elle part avec le brouillon, datée du moment où elle est choisie (issue #150). C'est la
    /// seule question de niveau : « 2 à 5 ans » donne le niveau confirmé et ses incréments fins.
    @Test func trainingAgeIsOptionalAndDated() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        #expect(model.profile.trainingAge == nil)
        model.setTrainingAge(.twoToFiveYears)
        #expect(model.profile.trainingAge == .twoToFiveYears && model.profile.trainingAgeSetAt == now)
        await model.continueFromProfile()
        #expect(model.profile.upperIncrementKg == 1.25 && model.profile.lowerIncrementKg == 2.5)
        let saved = try await fixture.profiles.load()
        #expect(saved?.trainingAge == .twoToFiveYears && saved?.strengthLevel == .advanced)
    }

    @Test func allowHealthPrefillsOnlyEmptyFields() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.heightCm = 170
        await model.allowHealth()
        #expect(model.step == .profile)
        #expect(model.profile.heightCm == 170)
        #expect(model.profile.weightKg == 74.5)
        #expect(model.profile.sex == .male)
        #expect(model.profile.birthDate != nil)
    }

    /// Les valeurs proposées par Apple Santé restent dans le formulaire : rien n'est enregistré (ni synchronisé) avant que
    /// l'étape du profil soit validée.
    @Test func healthHintsAreSavedOnlyOnceTheProfileIsValidated() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        await model.begin()
        model.profile.firstName = "Léa"
        await model.allowHealth()
        #expect(model.profile.weightKg == 74.5 && model.profile.sex == .male)
        let draft = try #require(try await fixture.profiles.load())
        #expect(draft.firstName == "Léa")
        #expect(draft.sex == .unspecified && draft.birthDate == nil && draft.heightCm == nil && draft.weightKg == nil)
        model.profile.heightCm = 181
        await model.continueFromProfile()
        let validated = try #require(try await fixture.profiles.load())
        #expect(validated.weightKg == 74.5 && validated.sex == .male && validated.birthDate != nil && validated.heightCm == 181)
    }

    @Test func goingBackFromTheProfileStepDoesNotSaveHealthHints() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        await model.begin()
        await model.allowHealth()
        model.goBack()
        await model.skipHealth()
        let draft = try #require(try await fixture.profiles.load())
        #expect(draft.weightKg == nil && draft.sex == .unspecified)
    }

    @Test func resumingOnTheProfileStepFetchesHealthHintsAgain() async throws {
        let fixture = OnboardingFixture()
        try await fixture.profiles.save(UserProfile(firstName: "Léa", createdAt: now))
        fixture.stepStore.save(.profile)
        let model = fixture.makeModel()
        await model.start()
        #expect(model.step == .profile)
        #expect(model.profile.firstName == "Léa" && model.profile.weightKg == 74.5)
        #expect(try await fixture.profiles.load()?.weightKg == nil)
        await model.continueFromProfile()
        #expect(try await fixture.profiles.load()?.weightKg == 74.5)
    }

    @Test func allowHealthKeepsAnExplicitSex() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.sex = .female
        await model.allowHealth()
        #expect(model.profile.sex == .female)
    }

    @Test func allowHealthFailureShowsAMessageAndStillAdvances() async {
        let model = OnboardingFixture(health: UnavailableHealthSource()).makeModel()
        await model.start()
        await model.allowHealth()
        #expect(model.step == .profile)
        #expect(model.errorMessage != nil)
        #expect(model.profile.weightKg == nil)
    }

    @Test func skipHealthGoesToProfileAndCalibratesByCheckIn() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        await model.skipHealth()
        #expect(model.step == .profile)
        #expect(model.profile.weightKg == nil)
        await model.continueFromProfile()
        await model.continueFromGoals()
        await model.continueFromConstraints()
        await model.adoptProgram()
        #expect(model.step == .calibration)
        guard case .needsCheckIn(let missing, let baseline) = model.calibration else {
            Issue.record("expected a check-in, got \(model.calibration)")
            return
        }
        #expect(missing == Factor.allCases)
        #expect(baseline.nightsAnalyzed == 0)
    }

    /// Sans ancienneté, le niveau déjà enregistré décide des incréments, comme avant.
    @Test func profileLevelSetsIncrements() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.strengthLevel = .advanced
        await model.continueFromProfile()
        #expect(model.step == .goals)
        #expect(model.profile.upperIncrementKg == 1.25)
        #expect(model.profile.lowerIncrementKg == 2.5)
    }

    @Test func goalsRecommendATemplate() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.focus = 0.2
        model.profile.trainingDaysPerWeek = 3
        await model.continueFromGoals()
        await model.continueFromConstraints()
        #expect(model.step == .program)
        #expect(model.recommendedTemplateID == "ppl-3")
        #expect(model.selectedTemplateID == "ppl-3")
    }

    @Test func adoptingActivatesTheProgram() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await OnboardingFixture.adoptRecommended(model)
        let programs = try await fixture.programs.programs(includeArchived: false)
        #expect(programs.count == 1)
        #expect(model.profile.activeProgramID == programs.first?.id)
        #expect(programs.first?.templateID == model.selectedTemplateID)
        #expect(try await fixture.profiles.load()?.activeProgramID == programs.first?.id)
        #expect(fixture.stepStore.load() == .calibration)
    }

    @Test func readoptingReplacesThePreviousProgram() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await OnboardingFixture.adoptRecommended(model)
        let first = model.profile.activeProgramID
        model.goBack()
        #expect(model.step == .program)
        let other = try #require(fixture.environment.library.programTemplates.first { $0.id != model.selectedTemplateID })
        model.selectedTemplateID = other.id
        await model.adoptProgram()
        let programs = try await fixture.programs.programs(includeArchived: true)
        #expect(programs.count == 1)
        #expect(programs.first?.templateID == other.id)
        #expect(model.profile.activeProgramID == programs.first?.id)
        #expect(model.profile.activeProgramID != first)
    }

    @Test func customProgramLeavesNoActiveProgram() async throws {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await OnboardingFixture.adoptRecommended(model)
        model.goBack()
        model.choseCustomProgram = true
        await model.adoptProgram()
        #expect(model.profile.activeProgramID == nil)
        #expect(try await fixture.programs.programs(includeArchived: true).isEmpty)
        #expect(model.step == .calibration)
    }

    @Test func goodNightCalibrationScoresOptimal() async throws {
        let model = OnboardingFixture().makeModel()
        await OnboardingFixture.adoptRecommended(model)
        let (recovery, baseline) = try #require(scored(model.calibration))
        #expect(recovery.category == .optimal)
        #expect(baseline.nightsAnalyzed == 60)
    }

    @Test func threeNightsCalibrationNeedsCheckInThenScores() async throws {
        let model = OnboardingFixture(scenario: .threeNights).makeModel()
        await OnboardingFixture.adoptRecommended(model)
        guard case .needsCheckIn = model.calibration else {
            Issue.record("expected a check-in, got \(model.calibration)")
            return
        }
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        let (recovery, baseline) = try #require(scored(model.calibration))
        #expect(recovery.isEstimated)
        #expect(recovery.score == 75)
        #expect(baseline.nightsAnalyzed == 3)
    }

    @Test func submitCheckInWaitsForEveryAnswer() async {
        let model = OnboardingFixture(scenario: .noData).makeModel()
        await OnboardingFixture.adoptRecommended(model)
        model.checkIn.selection = [.sleep: 3]
        await model.submitCheckIn()
        guard case .needsCheckIn = model.calibration else {
            Issue.record("expected a check-in, got \(model.calibration)")
            return
        }
    }

    /// 5 séances, curseur à 0,4 : 3 de musculation (Full Body, le modèle le plus proche) et les 2 sorties demandées.
    @Test func weekProposalSplitsDays() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.trainingDaysPerWeek = 5
        model.profile.focus = 0.4
        #expect(model.requestedRuns == 2)
        #expect(model.weekProposal.strength == 3)
        #expect(model.weekProposal.runs == 2)
    }

    /// Cinq séances avec trois jours de repos obligatoires ne tiennent pas dans la semaine : l'écran le signale.
    @Test func sessionsBeyondTheFreeDaysAreFlagged() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.trainingDaysPerWeek = 5
        model.profile.restWeekdays = [.monday, .wednesday]
        #expect(model.freeWeekdayCount == 5)
        #expect(!model.sessionsExceedFreeDays)
        model.profile.restWeekdays = [.monday, .wednesday, .friday]
        #expect(model.freeWeekdayCount == 4)
        #expect(model.sessionsExceedFreeDays)
        model.profile.trainingDaysPerWeek = 4
        #expect(!model.sessionsExceedFreeDays)
    }

    @Test func goBackStepsBackAndRemembersIt() async {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        await model.begin()
        model.goBack()
        #expect(model.step == .welcome)
        #expect(fixture.stepStore.load() == .welcome)
        model.goBack()
        #expect(model.step == .welcome)
    }
}
