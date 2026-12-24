import Foundation
import PulseDomain
import PulseServices
import Testing

/// The plateau of an exercise over fixed sessions: the estimated 1RM (Brzycki) of the best set of each session, four
/// sessions counted without progress and at least three weeks.
struct PlateauDetectorTests {
    private let now = TestClock.date("2026-11-20T18:00")
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let fatigue = SessionAdjustment(kind: .rest, reason: "Repos rallongés de 45 secondes", value: 45)

    private func day(_ daysAgo: Int) -> Date {
        TestClock.calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
    }

    /// A bench session `daysAgo` days ago: a warm-up, then the sets `(charge, répétitions)`.
    /// `planned`: the load proposed that day on each working set.
    private func session(_ daysAgo: Int, _ sets: [(Double, Int)], status: SessionStatus = .completed,
                         applied: [SessionAdjustment] = [], refused: [SessionAdjustment] = [],
                         planned: Double? = nil) -> WorkoutSession {
        let start = day(daysAgo)
        let warmup = WorkoutSet(order: 0, exercise: bench, exerciseName: "Bench", setType: .warmup, actualWeightKg: 120,
                                actualReps: 5)
        let working = sets.enumerated().map { index, set in
            WorkoutSet(order: index + 1, exercise: bench, exerciseName: "Bench", setType: .working, plannedWeightKg: planned,
                       actualWeightKg: set.0, actualReps: set.1)
        }
        return WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: status, title: "Push",
                              appliedAdjustments: applied, refusedAdjustments: refused, sets: [warmup] + working,
                              createdAt: start, updatedAt: start)
    }

    private func plateau(_ sessions: [WorkoutSession], loadKind: LoadKind = .external) -> ExercisePlateau? {
        PlateauDetector.plateau(for: bench, in: sessions, loadKind: loadKind, now: now, calendar: TestClock.calendar)
    }

    /// 80 × 5 (90 kg estimated) 30 days ago, then four sessions that do no more over 4 weeks.
    private var stalled: [WorkoutSession] {
        [session(37, [(77.5, 5)]), session(30, [(80, 5), (80, 4)]), session(23, [(80, 5)]), session(16, [(77.5, 6)]),
         session(9, [(80, 4)]), session(2, [(80, 5)])]
    }

    @Test func fourSessionsWithoutProgressOverThreeWeeksAreAPlateau() throws {
        let found = try #require(plateau(stalled))
        #expect(found.bestKg == 90 && found.bestDate == day(30))
        #expect(found.recentBestKg == 90)   // 80 × 5 refait, sans mieux
        #expect(found.sessionCount == 4 && found.lastDate == day(2) && found.excludedCount == 0)
    }

    @Test func aBetterSessionInTheWindowIsProgress() {
        var sessions = stalled
        sessions[4] = session(9, [(82.5, 5)])
        #expect(plateau(sessions) == nil)
    }

    @Test func threeSessionsSinceTheBestAreNotEnough() {
        #expect(plateau(Array(stalled.dropLast())) == nil)
    }

    @Test func fourSessionsInLessThanThreeWeeksAreNotAPlateau() {
        let sessions = [session(20, [(77.5, 5)]), session(18, [(80, 5)]), session(14, [(80, 5)]), session(10, [(80, 4)]),
                        session(6, [(77.5, 6)]), session(2, [(80, 5)])]
        // From the best (18 days) to the last session (2 days): 16 days.
        #expect(plateau(sessions) == nil)
    }

    @Test func fatigueAndDeloadSessionsDoNotCount() throws {
        // The best at 30 days, then two counted sessions, one under fatigue (applied), one in deload: no plateau yet.
        let deload = SessionAdjustment(kind: .deload, reason: "Semaine de décharge", value: 0.4)
        let partial = [session(37, [(77.5, 5)]), session(30, [(80, 5)]), session(25, [(80, 5)]),
                       session(20, [(70, 5)], applied: [fatigue]), session(15, [(72.5, 5)], applied: [deload]),
                       session(10, [(80, 4)])]
        #expect(plateau(partial) == nil)
        let found = try #require(plateau(partial + [session(5, [(77.5, 6)]), session(2, [(80, 5)])]))
        #expect(found.sessionCount == 4 && found.excludedCount == 2)
    }

    @Test func aReturnAfterAPauseRestartsTheCount() throws {
        // Five weeks without bench between 77 and 42 days. The resumption session, with lowered loads, does not count, and the
        // best from before the break (85 × 5) is no longer a reference.
        let resumed = [session(84, [(77.5, 5)]), session(77, [(85, 5)]), session(42, [(72.5, 5)]), session(35, [(80, 5)]),
                       session(28, [(80, 4)]), session(21, [(77.5, 6)]), session(14, [(80, 5)])]
        #expect(plateau(resumed) == nil)
        let found = try #require(plateau(resumed + [session(7, [(80, 4)])]))
        #expect(found.bestKg == 90 && found.bestDate == day(35))
        #expect(found.sessionCount == 4 && found.excludedCount == 0)
    }

    @Test func threeWeeksOffAreNotAReturnAnyMore() throws {
        // Three weeks without bench (issue #149: resumption starts beyond four weeks): the 42-day session counts, and the best
        // from before (85 × 5) stays the reference.
        let worked = [session(70, [(77.5, 5)]), session(63, [(85, 5)]), session(42, [(72.5, 5)]), session(35, [(80, 5)]),
                      session(28, [(80, 4)]), session(21, [(77.5, 6)]), session(14, [(80, 5)])]
        let found = try #require(plateau(worked))
        #expect(found.bestDate == day(63))
    }

    @Test func anOldReturnAfterTwoToFourWeeksStillRestartsTheCount() throws {
        // Three weeks without bench, recorded with the old scale (#116): the 42-day session had received −10% (72.5 kg planned
        // after 85 kg). Its loads were lowered on purpose: it stays a resumption, and the best from before the break is no
        // longer a reference.
        let resumed = [session(70, [(77.5, 5)]), session(63, [(85, 5)]), session(42, [(72.5, 5)], planned: 72.5),
                       session(35, [(80, 5)]), session(28, [(80, 4)]), session(21, [(77.5, 6)]), session(14, [(80, 5)])]
        #expect(plateau(resumed) == nil)
        let found = try #require(plateau(resumed + [session(7, [(80, 4)])]))
        #expect(found.bestDate == day(35) && found.excludedCount == 0)
        // The same planned loads as last time: not a resumption.
        var kept = resumed
        kept[2] = session(42, [(72.5, 5)], planned: 85)
        #expect(try #require(plateau(kept)).bestDate == day(63))
    }

    @Test func sessionsWithoutAnEstimateStillBridgeThePause() throws {
        // Two sessions at 15 reps (no estimated 1RM) between 77 and 42 days: the bench never left the week, the 42-day session
        // is not a resumption and the best from before (85 × 5) stays the reference.
        let highReps = [session(70, [(60, 15)]), session(63, [(60, 15)]), session(56, [(60, 15)]), session(49, [(60, 15)])]
        let worked = [session(84, [(77.5, 5)]), session(77, [(85, 5)])] + highReps
            + [session(42, [(72.5, 5)]), session(35, [(80, 5)]), session(28, [(80, 4)]), session(21, [(77.5, 6)]),
               session(14, [(80, 5)]), session(7, [(80, 4)])]
        let found = try #require(plateau(worked))
        #expect(found.bestDate == day(77) && found.excludedCount == 0)
    }

    // MARK: - Reduction proposed on a plateau

    /// The `stalled` plateau, one week earlier: it shows at the start of a session 2 days ago.
    private var stalledUntilLastWeek: [WorkoutSession] {
        [session(44, [(77.5, 5)]), session(37, [(80, 5), (80, 4)]), session(30, [(80, 5)]), session(23, [(77.5, 6)]),
         session(16, [(80, 4)]), session(9, [(80, 5)])]
    }

    @Test func aSessionThatKeptThePlateauDropRestartsTheCount() {
        // −10% proposed and kept (72.5 kg planned after 80 kg): the lighter session does not count, and the plateau is not
        // proposed again until four sessions and three weeks have passed.
        let lowered = stalledUntilLastWeek + [session(2, [(72.5, 8)], planned: 72.5)]
        #expect(plateau(lowered) == nil)
        #expect(PlateauDetector.plateaus(of: [bench], in: lowered, directory: LiveFixtures.directory,
                                         now: now, calendar: TestClock.calendar).isEmpty)
    }

    @Test func aPlateauDropKeptAfterADeloadWeekRestartsTheCount() {
        // The plateau shows after the 9-day session (80 kg). The deload (5 days, 72.5 kg) does not get the plateau reduction,
        // which does not lower more than it does. The next session starts from the last time outside a deload, 80 kg − 10%:
        // 72.5 kg planned, as much as the deload but less than 80 kg. It kept the reduction: the plateau is not proposed a
        // second time (72.5 − 10% the session after, −19% in all).
        let deload = SessionAdjustment(kind: .deload, reason: "Semaine de décharge", value: 0.4)
        let sessions = stalledUntilLastWeek + [session(5, [(72.5, 8)], applied: [deload], planned: 72.5),
                                              session(2, [(72.5, 8)], planned: 72.5)]
        #expect(plateau(sessions) == nil)
        #expect(PlateauDetector.plateaus(of: [bench], in: sessions, directory: LiveFixtures.directory,
                                         now: now, calendar: TestClock.calendar).isEmpty)
    }

    @Test func aPlateauDropPutBackIsNotARestart() throws {
        // « Remettre »: the session kept 80 kg planned. The plateau stays, and the reduction is proposed again.
        let restored = stalledUntilLastWeek + [session(2, [(80, 5)], planned: 80)]
        #expect(try #require(plateau(restored)).lastDate == day(2))
    }

    @Test func aLowerLoadWithoutAPlateauIsNotARestart() throws {
        // A lighter session before the plateau shows (only three sessions): it counts like the others.
        let early = [session(30, [(80, 5)]), session(23, [(80, 5)]), session(16, [(72.5, 6)], planned: 72.5),
                     session(9, [(80, 5)]), session(2, [(80, 4)])]
        #expect(try #require(plateau(early)).sessionCount == 4)
    }

    @Test func refusedFatigueAdjustmentsStillMarkAFatigueDay() {
        let cap = SessionAdjustment(kind: .rpeCap, reason: "Effort plafonné à RPE 7,5", value: 7.5)
        let normalRest = SessionAdjustment(kind: .rest, reason: "Repos rallongés de 15 secondes", value: 15)
        let deload = SessionAdjustment(kind: .deload, reason: "Semaine de décharge", value: 0.4)
        #expect(!PlateauDetector.counts(session(1, [], refused: [cap])))
        #expect(!PlateauDetector.counts(session(1, [], refused: [fatigue])))
        #expect(!PlateauDetector.counts(session(1, [], applied: [SessionAdjustment(kind: .volume, reason: "", value: -2)])))
        // A normal day (rest +15 s), a refused deload or a session without a score count.
        #expect(PlateauDetector.counts(session(1, [], applied: [normalRest])))
        #expect(PlateauDetector.counts(session(1, [], refused: [deload, normalRest])))
        #expect(PlateauDetector.counts(session(1, [])))
    }

    @Test func setsBeyondTwelveRepsAndSessionsInProgressAreIgnored() {
        var sessions = stalled
        sessions[3] = session(16, [(60, 15)])                       // pas d'estimation au-delà de 12 répétitions
        #expect(plateau(sessions) == nil)
        sessions[3] = session(16, [(80, 5)], status: .inProgress)
        #expect(plateau(sessions) == nil)
    }

    @Test func abandonedSessionsCountLikeTheSheetCurve() throws {
        // Like the curve and the records of the detail screen: the sets done in an abandoned session count.
        var sessions = stalled
        sessions[3] = session(16, [(77.5, 6)], status: .abandoned)
        #expect(try #require(plateau(sessions)).sessionCount == 4)
    }

    @Test func repeatingTheSameBestDoesNotRestartTheClock() throws {
        // 80 × 5 three times a week for 6 weeks: the level is reached from the first session, 41 days ago.
        let sessions = stride(from: 41, through: 1, by: -2).map { session($0, [(80, 5)]) }
        let found = try #require(plateau(sessions))
        #expect(found.bestDate == day(41) && found.lastDate == day(1))
        #expect(found.sessionCount == sessions.count - 1)
    }

    @Test func alternatingFiveAndFourRepsIsStillAPlateau() throws {
        // 80 × 5 then 80 × 4 alternating: each 80 × 5 beats the session before, without ever exceeding 90 kg estimated.
        let sessions = [session(30, [(80, 5)]), session(23, [(80, 4)]), session(16, [(80, 5)]), session(9, [(80, 4)]),
                        session(2, [(80, 5)])]
        #expect(try #require(plateau(sessions)).sessionCount == 4)
    }

    @Test func aReboundAfterADipIsNotAPlateau() {
        // 100 × 5 45 and 38 days ago, an illness, then a climb from 80 to 87.5 kg in 3 weeks, below the old level.
        let sessions = [session(45, [(100, 5)]), session(38, [(100, 5)]), session(23, [(80, 5)]), session(16, [(82.5, 5)]),
                        session(9, [(85, 5)]), session(2, [(87.5, 5)])]
        #expect(plateau(sessions) == nil)
    }

    @Test func onlyExternalLoadsHaveAPlateau() {
        #expect(plateau(stalled, loadKind: .bodyweight) == nil)
        #expect(plateau(stalled, loadKind: .assisted) == nil)
    }

    @Test func anExerciseLeftAsideHasNoPlateau() {
        // The last session dates from 32 days ago: the exercise is no longer worked.
        let old = stalled.map { session in
            var moved = session
            moved.startedAt = session.startedAt.addingTimeInterval(-30 * 86_400)
            return moved
        }
        #expect(plateau(old) == nil)
    }

    @Test func aBestFromBeforeALongBreakIsForgotten() {
        // 100 × 5 160 days ago, then a resumption below that level but progressing: no plateau.
        let sessions = [session(160, [(100, 5)]), session(30, [(70, 5)]), session(23, [(72.5, 5)]), session(16, [(75, 5)]),
                        session(9, [(77.5, 5)]), session(2, [(80, 5)])]
        #expect(plateau(sessions) == nil)
    }

    @Test func theExplanationSaysHowItIsComputed() throws {
        let found = try #require(plateau(stalled))
        #expect(found.explanation(calendar: TestClock.calendar) == """
            Pulse estime ton 1RM avec la formule de Brzycki et garde la meilleure série de chaque séance. Ton meilleur 1RM estimé \
            des 3 derniers mois : 90 kg le 21 octobre. Les 4 séances suivantes, sur 4 semaines, n'ont pas fait mieux (au mieux \
            90 kg).
            """)
        var excluded = found
        excluded.excludedCount = 2
        #expect(excluded.explanation(calendar: TestClock.calendar, spoken: true).hasSuffix(
            "(au mieux 90 kilos). 2 séances faites en fatigue, en décharge ou en reprise ne sont pas comptées."))
        #expect(ExercisePlateau.tips(variant: "Développé haltères").last
            == "Le remplacer quelques semaines par une variante, comme Développé haltères.")
    }
}
