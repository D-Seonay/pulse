import Foundation
import PulseContent
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing
@testable import TodayFeature

/// La carte d'une course et son allure cible (#244) : sortie longue raccourcie en fatigue modérée, fourchette tirée d'un effort
/// récent, glissée de 10 s/km en fatigue modérée, allure des efforts d'un fractionné guidé.
struct RunCardPaceTests {
    private let library = ContentLibrary.bundled
    private var directory: ExerciseDirectory { ExerciseDirectory(library: library, userExercises: []) }

    private func plan(_ templateID: String, on text: String) throws -> PlannedDay {
        let now = TodayClock.date(text)
        let template = try #require(library.programTemplate(id: templateID))
        let program = ProgramAdopter(library: library).adopt(template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: now)
        return TodayPlanner.plan(program: program, on: now, calendar: TodayClock.calendar)
    }

    private func recovery(_ score: Double, originalChosen: Bool? = nil) -> DailyRecovery {
        let now = TodayClock.date("2026-11-02T08:00")
        return DailyRecovery(day: TodayClock.date("2026-11-02T00:00"), score: score, category: RecoveryCategory(score: score),
                             isEstimated: false, calibration: .ready, originalSessionChosen: originalChosen,
                             createdAt: now, updatedAt: now)
    }

    private func run(_ state: SessionCardState) -> RunCard? {
        if case .run(let card) = state { return card }
        Issue.record("Une carte de course était attendue, obtenu \(state)")
        return nil
    }

    private func longRun(minutes: Int) -> RoutineDay {
        RoutineDay(order: 3, name: "Sortie longue", kind: .run, runType: .long, runTargetMinutes: minutes)
    }

    /// Un 5 km en 25:00 : allure 5 km de 5:00/km, une sortie facile entre 6:00 et 6:30/km.
    private let fiveK = RunPaceEffort(meters: 5_000, seconds: 1_500, date: TodayClock.date("2026-10-20T08:00"))

    @Test func longRunUnderFatigueIsShortened() throws {
        let scored = recovery(50)
        let session = TodaySession(plannedDay: .run(longRun(minutes: 75)), recovery: scored)
        let card = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(card.target == "1 h")
        #expect(card.suggestion == "Fatigue modérée : sortie longue raccourcie de 20 %, à allure facile.")
        #expect(card.launch.targetMinutes == 60 && card.launch.adjustmentNote == "raccourcie de 20 %, fatigue modérée")
        // « Séance d'origine » : la sortie reprend sa durée prévue.
        let restored = recovery(50, originalChosen: true)
        let original = try #require(run(SessionCardState.make(session: TodaySession(plannedDay: .run(longRun(minutes: 75)),
                                                                                    recovery: restored),
                                                              score: .scored(restored), directory: directory)))
        #expect(original.target == "1 h 15" && original.suggestion == nil && original.launch.targetMinutes == 75)
    }

    @Test func runCardShowsThePaceTarget() throws {
        let scored = recovery(80)
        let session = TodaySession(plannedDay: .run(longRun(minutes: 60)), recovery: scored)
        let card = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory,
                                                          paceSource: fiveK)))
        #expect(card.pace == "Allure cible 6:00\u{2013}6:30 /km")
        #expect(card.paceSpoken == "Allure cible : 6 minutes à 6 minutes 30 par kilomètre")
        #expect(card.launch.paceTarget?.source == fiveK)
        // Sans effort exploitable, pas de cible.
        let none = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(none.pace == nil && none.launch.paceTarget == nil)
    }

    @Test func paceTargetEasesUnderModerateFatigueUnlessTheOriginalIsChosen() throws {
        func pace(_ score: Double, originalChosen: Bool? = nil) throws -> String? {
            let scored = recovery(score, originalChosen: originalChosen)
            let session = TodaySession(plannedDay: .run(longRun(minutes: 60)), recovery: scored)
            return try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory,
                                                          paceSource: fiveK))).pace
        }
        #expect(try pace(50) == "Allure cible 6:10\u{2013}6:40 /km")
        #expect(try pace(50, originalChosen: true) == "Allure cible 6:00\u{2013}6:30 /km")
        #expect(try pace(70) == "Allure cible 6:00\u{2013}6:30 /km")
        // Sans score (check-in à faire), la cible est celle d'un jour ordinaire.
        let session = TodaySession(plannedDay: .run(longRun(minutes: 60)), recovery: nil)
        let unscored = try #require(run(SessionCardState.make(session: session, score: nil, directory: directory, paceSource: fiveK)))
        #expect(unscored.pace == "Allure cible 6:00\u{2013}6:30 /km")
    }

    @Test func guidedIntervalsShowTheEffortPace() throws {
        guard case .run(var day) = try plan("runner-strength", on: "2026-11-05T08:00") else {
            Issue.record("Une course était attendue")
            return
        }
        day = RunDayEditor.setIntervals(.standard, in: day)
        let scored = recovery(80)
        let card = try #require(run(SessionCardState.make(session: TodaySession(plannedDay: .run(day), recovery: scored),
                                                          score: .scored(scored), directory: directory, paceSource: fiveK)))
        #expect(card.pace == "Allure des efforts 4:55\u{2013}5:05 /km")
    }

    @Test func runPaceTextReadsInEnglishAndInMiles() throws {
        let target = RunPaceTarget(kind: .steady, range: RunPaceRange(fastest: 360, slowest: 390), source: fiveK)
        let english = AppLanguage.inEnglish {
            PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .metric, locale: AppLanguage.english)) {
                (SessionCardState.paceText(target), SessionCardState.paceText(target, spoken: true))
            }
        }
        #expect(english.0 == "Target pace 6:00\u{2013}6:30 /km")
        #expect(english.1 == "Target pace: 6 minutes to 6 minutes 30 per kilometer")
        let miles = PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .us)) { SessionCardState.paceText(target) }
        #expect(miles == "Allure cible 9:39\u{2013}10:28 /mi")
    }
}
