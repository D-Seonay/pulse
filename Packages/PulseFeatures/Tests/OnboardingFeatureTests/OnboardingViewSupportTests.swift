import Foundation
@testable import OnboardingFeature
import PulseContent
import PulseDomain
import PulseServices
import Testing

@MainActor
struct OnboardingViewSupportTests {
    // MARK: - Douleurs

    @Test func noPainShowsTheNoneChoice() {
        #expect(PainChoice.selection(for: []) == [.none])
        #expect(PainChoice.selection(for: [.knees, .wrists]) == [.area(.knees), .area(.wrists)])
    }

    @Test func tappingAnAreaWhileNoneIsSelectedKeepsOnlyTheArea() {
        let areas = PainChoice.areas(from: [.none, .area(.knees)], previous: [])
        #expect(areas == [.knees])
    }

    @Test func tappingNoneClearsTheCheckedAreas() {
        let areas = PainChoice.areas(from: [.area(.knees), .area(.wrists), .none], previous: [.knees, .wrists])
        #expect(areas.isEmpty)
    }

    @Test func untickingTheLastAreaLeavesNoPain() {
        #expect(PainChoice.areas(from: [], previous: [.knees]).isEmpty)
    }

    @Test func areasKeepTheDomainOrder() {
        let areas = PainChoice.areas(from: [.area(.wrists), .area(.shoulders)], previous: [.wrists])
        #expect(areas == [.shoulders, .wrists])
    }

    // MARK: - Aperçu de la semaine

    private func template(week: [String?], days: [TemplateDay]) -> ProgramTemplate {
        ProgramTemplate(
            id: "t", name: LocalizedText(fr: "T"), summary: LocalizedText(fr: "S"),
            recommendedFor: TemplateRecommendation(focus: .balanced, daysPerWeek: [3]), sessionsPerWeek: 3,
            days: days, suggestedWeek: week)
    }

    /// L'aperçu de la semaine que l'adoption de `template` donne, sans sortie ajoutée.
    private func preview(_ template: ProgramTemplate, rest: [Weekday] = []) -> [WeekPreviewDay] {
        ProgramWeekPreview.days(of: ProgramAdopter(library: .bundled).adopt(
            template, equipment: .fullGym, painAreas: [], restWeekdays: rest, now: Date(timeIntervalSince1970: 0)))
    }

    @Test func weekPreviewMapsDaysToKinds() {
        let days = [
            TemplateDay(id: "a", name: LocalizedText(fr: "A"), kind: .strength),
            TemplateDay(id: "r", name: LocalizedText(fr: "R"), kind: .run)
        ]
        let preview = preview(template(week: ["a", nil, "r", nil, "a", nil, nil], days: days))
        #expect(preview.map(\.weekday) == Weekday.allCases)
        #expect(preview.map(\.kind) == [.strength, .rest, .run, .rest, .strength, .rest, .rest])
    }

    @Test func weekPreviewPadsAShortWeekAndIgnoresUnknownDays() {
        let short = Program(template: template(week: ["ghost"], days: []), now: Date(timeIntervalSince1970: 0))
        let preview = ProgramWeekPreview.days(of: short)
        #expect(preview.count == 7)
        #expect(preview.allSatisfy { $0.kind == .rest })
    }

    @Test func everyBundledTemplatePreviewsItsSessions() {
        for template in ContentLibrary.bundled.programTemplates {
            let preview = preview(template)
            #expect(preview.count == 7)
            #expect(preview.filter { $0.kind != .rest }.count == template.sessionsPerWeek, "\(template.id)")
        }
    }

    private func bundled(_ id: String) throws -> ProgramTemplate {
        try #require(ContentLibrary.bundled.programTemplates.first { $0.id == id })
    }

    private func sessionWeekdays(_ preview: [WeekPreviewDay]) -> [Weekday] {
        preview.filter { $0.kind != .rest }.map(\.weekday)
    }

    @Test func weekPreviewMovesSessionsOffAnImposedRestDay() throws {
        let preview = preview(try bundled("ppl-3"), rest: [.wednesday])
        #expect(sessionWeekdays(preview) == [.monday, .thursday, .friday])
        #expect(ProgramWeekPreview.sessionCount(preview) == 3)
    }

    @Test func weekPreviewDropsSessionsThatFindNoRoom() throws {
        let preview = preview(try bundled("ppl-6"), rest: [.saturday, .sunday])
        #expect(sessionWeekdays(preview) == [.monday, .tuesday, .wednesday, .thursday, .friday])
        #expect(ProgramWeekPreview.sessionCount(preview) == 5)
    }

    @Test func weekPreviewShowsTheRunsAddedAtAdoption() throws {
        let adopted = ProgramAdopter(library: .bundled).adopt(
            try bundled("ppl-3"), equipment: .fullGym, painAreas: [], restWeekdays: [],
            split: WeekSplit(sessions: 5, runs: 2), now: Date(timeIntervalSince1970: 0))
        let preview = ProgramWeekPreview.days(of: adopted)
        #expect(preview.map(\.kind) == [.strength, .rest, .strength, .run, .strength, .rest, .run])
        #expect(ProgramWeekPreview.sessionCount(preview) == 5)
    }

    @Test func weekPreviewReadsOutEveryDay() {
        let days = preview(template(week: [nil, nil, nil, nil, nil, nil, nil], days: []))
        let label = ProgramWeekPreview.accessibilityLabel(for: days)
        #expect(label.hasPrefix("Lundi : repos, Mardi : repos"))
        #expect(label.hasSuffix("Dimanche : repos"))
    }

    // MARK: - Calibration

    @Test func calibrationExplanationNamesTheSkippedHealthAccess() {
        let skipped = OnboardingCopy.calibrationExplanation(healthSkipped: true)
        #expect(skipped.contains("Sans Apple Santé"))
        // L'action est dans Pulse : iOS ne liste pas Pulse dans Réglages › Santé tant que l'accès n'a pas été demandé.
        #expect(skipped.contains("Profil › Paramètres"))
        #expect(!skipped.contains("Réglages › Santé"))
        #expect(!skipped.contains("pas assez de nuits"))
    }

    @Test func calibrationExplanationKeepsTheNotEnoughNightsText() {
        let explanation = OnboardingCopy.calibrationExplanation(healthSkipped: false)
        #expect(explanation.hasPrefix("Pulse n'a pas assez de nuits"))
        // L'accès a pu être refusé sans que HealthKit le dise : la phrase dit où le vérifier, comme les Paramètres.
        #expect(explanation.contains("Santé → Partage → Apps → Pulse"))
    }

    // MARK: - Notification

    @Test func theNotificationNoteSaysWhereToTurnItOnLater() {
        #expect(OnboardingCopy.notificationNote(isOn: true, declined: false) == nil)
        #expect(OnboardingCopy.notificationNote(isOn: false, declined: false) == "Activable plus tard dans Profil › Paramètres.")
        #expect(OnboardingCopy.notificationNote(isOn: false, declined: true)
            == "Notifications refusées. Activables plus tard dans Profil › Paramètres.")
    }

    // MARK: - Ligne de base

    @Test func baselineRowsKeepOnlyTheKnownValues() {
        let full = BaselineSummary(
            hrvMeanMs: 54.4, hrvDeviationMs: 9.2, restingHeartRateMean: 49, restingHeartRateDeviation: 3,
            sleepMeanMinutes: 432, nightsAnalyzed: 31)
        let rows = BaselineRow.rows(from: full)
        #expect(rows.map(\.value) == ["54 ms", "49 bpm", "7 h 12"])
        #expect(rows.map(\.deviation) == ["± 9", "± 3", nil])
        let partial = BaselineSummary(
            hrvMeanMs: nil, hrvDeviationMs: nil, restingHeartRateMean: 50, restingHeartRateDeviation: nil,
            sleepMeanMinutes: nil, nightsAnalyzed: 3)
        #expect(BaselineRow.rows(from: partial).map(\.value) == ["50 bpm"])
        #expect(BaselineRow.rows(from: partial).first?.deviation == nil)
        let empty = BaselineSummary(
            hrvMeanMs: nil, hrvDeviationMs: nil, restingHeartRateMean: nil, restingHeartRateDeviation: nil,
            sleepMeanMinutes: nil, nightsAnalyzed: 0)
        #expect(BaselineRow.rows(from: empty).isEmpty)
    }

    // MARK: - VFC en attente de sa ligne de base

    private let partialBaseline = BaselineSummary(
        hrvMeanMs: 50, hrvDeviationMs: 8, restingHeartRateMean: 49, restingHeartRateDeviation: 3,
        sleepMeanMinutes: 432, nightsAnalyzed: 4)

    @Test func hrvWithoutItsBaselineStaysAsAPendingRow() {
        let measured = recovery(estimated: false, calibration: .calibrating(nights: 3), missing: [.hrv])
        let rows = BaselineRow.rows(from: partialBaseline, recovery: measured)
        #expect(rows.map(\.title).first == "Variabilité cardiaque")
        #expect(rows.first?.value == "ligne de base en cours, 3 sur 5 nuits")
        #expect(rows.first?.isPending == true)
        #expect(rows.first?.deviation == nil)
        #expect(rows.dropFirst().map(\.value) == ["49 bpm", "7 h 12"])
    }

    @Test func pendingHrvRowShowsEvenWithoutAnyOtherBaselineValue() {
        let empty = BaselineSummary(
            hrvMeanMs: nil, hrvDeviationMs: nil, restingHeartRateMean: nil, restingHeartRateDeviation: nil,
            sleepMeanMinutes: nil, nightsAnalyzed: 0)
        let measured = recovery(estimated: false, calibration: .calibrating(nights: 0), missing: [.hrv])
        #expect(BaselineRow.rows(from: empty, recovery: measured).map(\.value) == ["ligne de base en cours, 0 sur 5 nuits"])
    }

    @Test func hrvRowIsMeasuredOnceTheBaselineExists() {
        let calibrating = recovery(estimated: false, calibration: .calibrating(nights: 9))
        #expect(BaselineRow.rows(from: partialBaseline, recovery: calibrating).first?.value == "50 ms")
        // La VFC du jour manque mais la ligne de base existe : la ligne reste une mesure.
        let todayMissing = recovery(estimated: false, calibration: .calibrating(nights: 9), missing: [.hrv])
        #expect(BaselineRow.rows(from: partialBaseline, recovery: todayMissing).first?.isPending == false)
        let ready = recovery(estimated: false, calibration: .ready, missing: [.hrv])
        #expect(BaselineRow.rows(from: partialBaseline, recovery: ready).first?.isPending == false)
    }

    @Test func anEstimatedScoreHasNoPendingHrvRow() {
        let estimated = recovery(estimated: true, calibration: .calibrating(nights: 0), missing: Factor.allCases)
        #expect(BaselineRow.pendingHRVNights(estimated) == nil)
        #expect(BaselineRow.pendingHRVNights(nil) == nil)
    }

    // MARK: - Textes

    private func recovery(estimated: Bool, calibration: CalibrationState, missing: [Factor] = []) -> DailyRecovery {
        DailyRecovery(
            day: OnboardingClock.now, score: 70, category: .normal, isEstimated: estimated, missingFactors: missing,
            calibration: calibration, createdAt: OnboardingClock.now, updatedAt: OnboardingClock.now)
    }

    @Test func markerSaysEstimatedOrCalibrating() {
        #expect(OnboardingCopy.marker(for: recovery(estimated: true, calibration: .calibrating(nights: 0))) == "Estimé")
        #expect(OnboardingCopy.marker(for: recovery(estimated: false, calibration: .calibrating(nights: 9))) == "En calibration (9 nuits)")
        #expect(OnboardingCopy.marker(for: recovery(estimated: false, calibration: .ready)) == nil)
    }

    // MARK: - Modèle

    @Test func templatesPutTheRecommendedOneFirst() async {
        let model = OnboardingFixture().makeModel()
        await model.start()
        model.profile.focus = 0.9
        await model.continueFromGoals()
        await model.continueFromConstraints()
        let all = ContentLibrary.bundled.programTemplates
        let templates = model.templates
        #expect(templates.count == all.count)
        #expect(templates.first?.id == model.recommendedTemplateID)
        #expect(templates.first?.recommendedFor.focus == .endurance)
        #expect(Set(templates.map(\.id)) == Set(all.map(\.id)))
        #expect(templates.dropFirst().map(\.id) == all.map(\.id).filter { $0 != model.recommendedTemplateID })
    }

    @Test func templatesFollowTheLibraryBeforeAnyRecommendation() {
        let model = OnboardingFixture().makeModel()
        #expect(model.templates.map(\.id) == ContentLibrary.bundled.programTemplates.map(\.id))
    }

    @Test func suggestedBirthDateIsThirtyYearsAgoAtDayStart() {
        let model = OnboardingFixture().makeModel()
        #expect(model.suggestedBirthDate == OnboardingClock.date("1996-11-02T00:00"))
        #expect(model.latestBirthDate == OnboardingClock.now)
    }
}
