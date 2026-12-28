import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The « Séance du jour » card according to the session and the score: PPL 3 (Monday, November 2 = Push, Tuesday =
/// rest), runner-strength for the run (Thursday, November 5 = Intervals).
struct SessionCardStateTests {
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

    /// The card of a session planned `on`, under a daily score `score`.
    private func card(_ templateID: String = "ppl-3", on text: String = "2026-11-02T08:00", score: Double,
                      originalChosen: Bool? = nil) throws -> SessionCardState {
        let scored = recovery(score, originalChosen: originalChosen)
        let session = TodaySession(plannedDay: try plan(templateID, on: text), recovery: scored)
        return SessionCardState.make(session: session, score: .scored(scored), directory: directory)
    }

    private func strength(_ state: SessionCardState) -> StrengthCard? {
        if case .strength(let card) = state { return card }
        Issue.record("A strength card was expected, got \(state)")
        return nil
    }

    @Test func fatigueOnPushIsAnAdjustedCard() throws {
        let card = try #require(strength(try card(score: 50)))
        #expect(card.title == "Push, volume allégé")
        #expect(card.badge == .adjusted)
        #expect(card.summary.setCount == 15)
        #expect(card.showsWhy)
        #expect(card.originButton == "Rétablir la séance d'origine")
        #expect(card.startButton == "Démarrer la séance")
    }

    @Test func restoredCardOffersBackToAdjusted() throws {
        let card = try #require(strength(try card(score: 50, originalChosen: true)))
        #expect(card.title == "Push")
        #expect(card.badge == .planned)
        #expect(card.summary.setCount == 19)
        #expect(card.showsWhy)
        #expect(card.originButton == "Revenir à l'ajustée")
        #expect(card.startButton == "Démarrer quand même")
    }

    @Test func optimalCardIsPlannedWithoutWhy() throws {
        let card = try #require(strength(try card(score: 94)))
        #expect(card.title == "Push")
        #expect(card.badge == .planned)
        #expect(card.summary.setCount == 19)
        #expect(!card.showsWhy)
        #expect(card.originButton == nil)
        #expect(card.startButton == "Démarrer la séance")
    }

    /// Before 4:00, no daily score: even a session built on yesterday's score stays planned, without « Séance d'origine »
    /// (the choice would be refused, for lack of a score today).
    @Test func beforeFourTheCardIsPlanned() throws {
        let yesterday = recovery(50)
        let session = TodaySession(plannedDay: try plan("ppl-3", on: "2026-11-02T03:00"), recovery: yesterday)
        let state = SessionCardState.make(session: session, score: .beforeDayStart(yesterday: yesterday), directory: directory)
        let card = try #require(strength(state))
        #expect(card.title == "Push")
        #expect(card.badge == .planned)
        #expect(card.summary.setCount == 19)
        #expect(!card.showsWhy)
        #expect(card.originButton == nil)
        #expect(card.startButton == "Démarrer la séance")
    }

    @Test func overreachedProposesMobilityOrRest() throws {
        #expect(try card(score: 30) == .mobilityOrRest(dayName: "Push"))
    }

    @Test func overreachedRestoredShowsTheOriginal() throws {
        let card = try #require(strength(try card(score: 30, originalChosen: true)))
        #expect(card.title == "Push")
        #expect(card.badge == .planned)
        #expect(card.summary.setCount == 19)
        #expect(card.showsWhy)
        #expect(card.originButton == "Revenir à l'ajustée")
        #expect(card.startButton == "Démarrer quand même")
    }

    private func run(_ state: SessionCardState) -> RunCard? {
        if case .run(let card) = state { return card }
        Issue.record("A run card was expected, got \(state)")
        return nil
    }

    @Test func intervalsUnderFatigueSuggestAnEasyRun() throws {
        let card = try #require(run(try card("runner-strength", on: "2026-11-05T08:00", score: 50)))
        #expect(card.title == "Fractionné" && card.target == "30 min")
        #expect(card.suggestion == "Fatigue modérée : remplace le fractionné par une sortie facile de même durée.")
    }

    /// A guided intervals run under moderate fatigue: the card shows the lightened intervals, and the run starts with it.
    @Test func guidedIntervalsUnderFatigueLoseRepetitions() throws {
        guard case .run(var day) = try plan("runner-strength", on: "2026-11-05T08:00") else {
            Issue.record("A run was expected")
            return
        }
        day = RunDayEditor.setIntervals(IntervalWorkout(warmupMinutes: 10, repetitions: 8, effort: .meters(400),
                                                        recoverySeconds: 90, cooldownMinutes: 10), in: day)
        let scored = recovery(50)
        let session = TodaySession(plannedDay: .run(day), recovery: scored)
        let card = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(card.target == "10 min + 6 × 400 m, récup 1 min 30 + 10 min")
        #expect(card.targetSpoken == "Échauffement 10 minutes, 6 fois 400 mètres, récupération 1 minute 30, retour au calme 10 minutes")
        #expect(card.suggestion == "Fatigue modérée : 6 répétitions au lieu de 8, même effort et même récupération.")
        #expect(card.launch.runType == .intervals && card.launch.intervals?.repetitions == 6)
        #expect(card.launch.adjustmentNote == "6 répétitions au lieu de 8")
        // Well rested, the intervals run starts as described.
        let fresh = recovery(90)
        let full = try #require(run(SessionCardState.make(session: TodaySession(plannedDay: .run(day), recovery: fresh),
                                                          score: .scored(fresh), directory: directory)))
        #expect(full.launch.intervals?.repetitions == 8 && full.suggestion == nil)
    }

    /// A guided intervals run of a single repetition under moderate fatigue: an easy run of its estimated duration, on the
    /// card and in the launched run (10 min, 2 km at 6 min/km, 10 min: 32 min).
    @Test func singleGuidedRepetitionUnderFatigueRunsTheEstimatedDuration() throws {
        guard case .run(var day) = try plan("runner-strength", on: "2026-11-05T08:00") else {
            Issue.record("A run was expected")
            return
        }
        day = RunDayEditor.setIntervals(IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .meters(2_000),
                                                        recoverySeconds: 0, cooldownMinutes: 10), in: day)
        let scored = recovery(50)
        let session = TodaySession(plannedDay: .run(day), recovery: scored)
        let card = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(card.target == "32 min")
        #expect(card.suggestion == "Fatigue modérée : remplace le fractionné par une sortie facile de 32 min.")
        #expect(card.launch.runType == .easy && card.launch.intervals == nil && card.launch.targetMinutes == 32)
    }

    @Test func overreachedRunSuggestsRest() throws {
        let card = try #require(run(try card("runner-strength", on: "2026-11-05T08:00", score: 30)))
        #expect(card.title == "Fractionné" && card.target == "30 min")
        #expect(card.suggestion == "Surmenage : repos conseillé aujourd'hui, la course peut attendre.")
    }

    @Test func easyRunUnderFatigueKeepsTheRun() throws {
        let card = try #require(run(try card("runner-strength", on: "2026-11-02T08:00", score: 50)))
        #expect(card.title == "Sortie facile" && card.target == "40 min" && card.suggestion == nil)
    }

    /// The « Démarrer la course » button starts the run as the card shows it: intervals swapped for an easy run.
    @Test func runCardCarriesAdjustedLaunch() throws {
        let programID = UUID()
        let scored = recovery(50)
        let session = TodaySession(plannedDay: try plan("runner-strength", on: "2026-11-05T08:00"), recovery: scored)
        let state = SessionCardState.make(session: session, score: .scored(scored), directory: directory, programID: programID)
        let card = try #require(run(state))
        #expect(card.launch.runType == .easy)
        #expect(card.launch.programID == programID)
        #expect(card.launch.targetMinutes == 30)
        #expect(card.launch.adjustmentNote == "au lieu du fractionné")
    }

    /// « Séance d'origine » restored: the run starts as planned, without the swap.
    @Test func restoredRunCardLaunchesThePlannedRun() throws {
        let card = try #require(run(try card("runner-strength", on: "2026-11-05T08:00", score: 50, originalChosen: true)))
        #expect(card.launch.runType == .intervals)
        #expect(card.launch.adjustmentNote == nil)
    }

    /// With the day's run done, the card stays the run card but without « Démarrer la course » or instruction.
    @Test func aDoneRunHidesTheStartButton() throws {
        let scored = recovery(50)
        let session = TodaySession(plannedDay: try plan("runner-strength", on: "2026-11-05T08:00"), recovery: scored)
        let done = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory,
                                                          runDone: true)))
        #expect(done.isDone)
        #expect(done.suggestion == nil)
        #expect(done.title == "Fractionné")
        let toDo = try #require(run(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(!toDo.isDone)
        #expect(toDo.suggestion != nil)
    }

    @Test func restDaySuggestsMobilityUnder65() throws {
        let rest = try plan("ppl-3", on: "2026-11-03T08:00")
        guard case .rest(let next) = rest else {
            Issue.record("A rest day was expected, got \(rest)")
            return
        }
        #expect(next?.weekday == .wednesday)
        func state(_ score: TodayScore) -> SessionCardState {
            let scored: DailyRecovery? = if case .scored(let recovery) = score { recovery } else { nil }
            return SessionCardState.make(session: TodaySession(plannedDay: rest, recovery: scored), score: score, directory: directory)
        }
        #expect(state(.scored(recovery(58))) == .rest(next: next, suggestsMobility: true))
        // 64.6 displays as « 65 » but stays moderate fatigue: the suggestion follows the raw score.
        #expect(state(.scored(recovery(64.6))) == .rest(next: next, suggestsMobility: true))
        #expect(state(.scored(recovery(65))) == .rest(next: next, suggestsMobility: false))
        #expect(state(.scored(recovery(70))) == .rest(next: next, suggestsMobility: false))
        #expect(state(.needsCheckIn(missing: Factor.allCases)) == .rest(next: next, suggestsMobility: false))
    }

    /// #168: the rest day card says « demain » when the next session is the next day, like the Session tab.
    @Test @MainActor func restDayNamesTomorrow() throws {
        let rest = try plan("ppl-3", on: "2026-11-03T08:00")
        guard case .rest(let found) = rest, let next = found else {
            Issue.record("A rest day with a next session was expected, got \(rest)")
            return
        }
        #expect(SessionCard.nextSessionText(next, today: .tuesday) == "Prochaine séance : \(next.day.name), demain")
        #expect(SessionCard.nextSessionText(next, today: .monday) == "Prochaine séance : \(next.day.name), mercredi")
        #expect(SessionCard.nextSessionText(next, today: nil) == "Prochaine séance : \(next.day.name), mercredi")
    }

    // MARK: - Session done or in progress

    private let doneCard = DoneCard(title: "Push", durationMinutes: 55, setCount: 18, tonnageKg: 6_420, recordCount: 2)

    private func card(_ templateID: String = "ppl-3", on text: String = "2026-11-02T08:00", score: Double,
                      done: DoneCard? = nil, inProgress: String? = nil) throws -> SessionCardState {
        let scored = recovery(score)
        let session = TodaySession(plannedDay: try plan(templateID, on: text), recovery: scored)
        return SessionCardState.make(session: session, score: .scored(scored), directory: directory, done: done,
                                     inProgressTitle: inProgress)
    }

    @Test func aDoneSessionReplacesTheStrengthCard() throws {
        #expect(try card(score: 94, done: doneCard) == .done(doneCard))
        #expect(try card(score: 50, done: doneCard) == .done(doneCard))
    }

    @Test func aRunningSessionWinsOverEverything() throws {
        #expect(try card(score: 94, done: doneCard, inProgress: "Push") == .inProgress(title: "Push"))
        #expect(try card("runner-strength", on: "2026-11-05T08:00", score: 50, inProgress: "Séance libre")
            == .inProgress(title: "Séance libre"))
        #expect(try card(score: 30, inProgress: "Push") == .inProgress(title: "Push"))
    }

    /// A recap only replaces « Démarrer »: a rest day keeps its card.
    @Test func aDoneSessionLeavesARestDayAlone() throws {
        let state = try card(on: "2026-11-03T08:00", score: 80, done: doneCard)
        guard case .rest = state else {
            Issue.record("A rest day was expected, got \(state)")
            return
        }
    }

    @Test func doneCardTexts() {
        #expect(doneCard.durationText == "55 min")
        #expect(doneCard.setsText == "18 séries")
        #expect(doneCard.tonnageText == "6420 kg")
        #expect(doneCard.recordsText == "2 records")
        #expect(DoneCard(title: "", durationMinutes: 60, setCount: 1, tonnageKg: 80.5, recordCount: 1).setsText == "1 série")
        #expect(DoneCard(title: "", durationMinutes: 60, setCount: 1, tonnageKg: 80.5, recordCount: 1).recordsText == "1 record")
        #expect(DoneCard(title: "", durationMinutes: 60, setCount: 1, tonnageKg: 80.5, recordCount: 0).recordsText == nil)
        #expect(DoneCard(title: "", durationMinutes: 75, setCount: 1, tonnageKg: 80.5, recordCount: 0).durationText == "1 h 15")
    }

    @Test func noProgramCard() {
        let session = TodaySession(plannedDay: .noProgram, recovery: recovery(50))
        #expect(SessionCardState.make(session: session, score: .scored(recovery(50)), directory: directory) == .noProgram)
    }

    @Test func aMixedDayCardNeverClaimsABlockAdjustment() throws {
        var mixed = RoutineDay(order: 0, name: "Hyrox mixte", kind: .strength,
                               exercises: [RoutineExercise(order: 0, exercise: .content(id: "bench-press-barbell"), sets: 4, repsMin: 8,
                                                           repsMax: 12, targetRPE: 8, restSeconds: 90)])
        mixed.mixedCircuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
                                                             MixedStep(exerciseID: "sled-push", target: .meters(50))])
        let block = TrainingBlock(weeks: 6, startDayKey: "2026-11-02")
        let scored = recovery(80)
        // Week 5 intensifies, week 6 is the planned deload; the day is neither raised nor lightened.
        for date in ["2026-12-02T10:00", "2026-12-09T10:00"] {
            let today = try #require(BlockSchedule.today(block: block, profile: nil, now: TodayClock.date(date),
                                                         calendar: TodayClock.calendar))
            let session = TodaySession(plannedDay: .strength(mixed), recovery: scored, deload: true, block: today)
            let card = try #require(strength(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
            #expect(card.blockNote == BlockText.weekLine(today.week), "\(date)")
            #expect(!card.showsWhy)
        }
    }
}
