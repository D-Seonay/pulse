import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct SessionStatsTests {
    private let now = TestClock.date("2026-11-20T12:00")
    private var calendar: Calendar { TestClock.calendar }
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let pullUp = ExerciseReference.content(id: "pull-up")
    private let dips = ExerciseReference.content(id: "assisted-dips-machine")
    private let directory = ExerciseDirectory(library: .bundled, userExercises: [])

    private func day(_ daysAgo: Int) -> Date {
        calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))?.addingTimeInterval(18 * 3_600) ?? now
    }

    private func set(_ weight: Double?, _ reps: Int?, _ type: SetType = .working, on exercise: ExerciseReference? = nil,
                     rpe: Double? = nil, planned: (Double?, Int?) = (nil, nil)) -> WorkoutSet {
        WorkoutSet(order: 0, exercise: exercise ?? bench, exerciseName: "Exercice", setType: type, plannedWeightKg: planned.0,
                   plannedReps: planned.1, actualWeightKg: weight, actualReps: reps, rpe: rpe)
    }

    private func session(daysAgo: Int, title: String = "Push", routine: UUID? = nil, minutes: Double? = 60,
                         status: SessionStatus = .completed, kind: SessionKind = .strength, sets: [WorkoutSet] = []) -> WorkoutSession {
        let start = day(daysAgo)
        return WorkoutSession(startedAt: start, kind: kind, source: .pulse, status: status, routineDayID: routine, title: title,
                              durationMinutes: minutes, sets: sets.enumerated().map { index, set in
                                  var set = set
                                  set.order = index
                                  return set
                              }, createdAt: start, updatedAt: start)
    }

    private func stats(_ sessions: [WorkoutSession], period: StatsPeriod = .month) -> SessionStats {
        SessionStats.make(sessions: sessions, directory: directory, period: period, now: now, calendar: calendar)
    }

    // MARK: Zones de répétitions

    @Test func repZonesCountLoadedWorkingSets() {
        let sets = [
            set(40, 10, .warmup), set(100, 5), set(90, 6), set(80, 12), set(60, 15), set(50, 20, .drop), set(70, 4, .failure),
            set(nil, 10, on: pullUp), set(10, 8, on: pullUp), set(20, 8, on: dips), set(100, 0)
        ]
        let result = stats([session(daysAgo: 1, sets: sets), session(daysAgo: 2), session(daysAgo: 3)])
        // Hors échauffement : 100 × 5, 70 × 4 ; 90 × 6, 80 × 12, tractions lestées 10 × 8 ; 60 × 15, dégressive 50 × 20. Les
        // tractions au poids du corps et l'assisté ne sont pas chargés.
        #expect(result.repZones.map(\.zone) == [.low, .medium, .high])
        #expect(result.repZones.map(\.sets) == [2, 3, 2])
        #expect(result.showsRepZones)
    }

    @Test func repZonesNeedThreeSessions() {
        let result = stats([session(daysAgo: 1, sets: [set(100, 5)]), session(daysAgo: 2, sets: [set(100, 5)])])
        #expect(result.sessionsInPeriod == 2)
        #expect(!result.showsRepZones)
        #expect(SessionStats.minimumSessionsForZones == 3)
    }

    // MARK: Séries par type

    @Test func setsAreCountedByType() {
        let sets = [set(40, 10, .warmup), set(60, 5, .warmup), set(100, 5), set(100, 5), set(70, 8, .drop), set(90, 6, .failure)]
        let result = stats([session(daysAgo: 1, sets: sets), session(daysAgo: 40, sets: [set(100, 5)])])
        #expect(result.setTypes.map(\.type) == [.working, .warmup, .drop, .failure])
        #expect(result.setTypes.map(\.sets) == [2, 2, 1, 1])
    }

    // MARK: RPE et durée

    @Test func averageRPEReadsRatedNonWarmupSetsAgainstThePreviousPeriod() {
        let current = session(daysAgo: 1, sets: [set(40, 10, .warmup, rpe: 5), set(100, 5, rpe: 8), set(100, 5, rpe: 9),
                                                 set(100, 5)])
        let previous = session(daysAgo: 35, sets: [set(95, 5, rpe: 7.5)])
        let result = stats([current, previous])
        #expect(result.averageRPE == StatsComparison(value: 8.5, previous: 7.5))
    }

    @Test func averageRPEIsMissingWithoutARatedSet() {
        let result = stats([session(daysAgo: 1, sets: [set(100, 5)])])
        #expect(result.averageRPE == nil)
    }

    /// RPE coupé sur un exercice (Overload, `SPEC.md` §7.8) : ses RPE enregistrés sont masqués de la moyenne, sur la période
    /// comme sur celle d'avant, sans être effacés des séances.
    @Test func averageRPEHidesTheExercisesWhoseRPEIsTurnedOff() {
        let current = session(daysAgo: 1, sets: [set(100, 5, rpe: 8), set(0, 8, on: pullUp, rpe: 6)])
        let previous = session(daysAgo: 35, sets: [set(0, 8, on: pullUp, rpe: 7)])
        let hidden = SessionStats.make(sessions: [current, previous], directory: directory, period: .month, now: now,
                                       calendar: calendar, rpeHidden: [pullUp])
        #expect(hidden.averageRPE == StatsComparison(value: 8, previous: nil))
        #expect(current.sets[1].rpe == 6)
        #expect(stats([current, previous]).averageRPE == StatsComparison(value: 7, previous: 7))
    }

    @Test func averageRPEIsMissingWhenOnlyHiddenExercisesAreRated() {
        let result = SessionStats.make(sessions: [session(daysAgo: 1, sets: [set(100, 5, rpe: 8)])], directory: directory,
                                       period: .month, now: now, calendar: calendar, rpeHidden: [bench])
        #expect(result.averageRPE == nil)
    }

    @Test func averageDurationComparesWithThePreviousPeriod() {
        let result = stats([session(daysAgo: 1, minutes: 50), session(daysAgo: 2, minutes: 70), session(daysAgo: 3, minutes: nil),
                            session(daysAgo: 40, minutes: 45)])
        #expect(result.averageMinutes == StatsComparison(value: 60, previous: 45))
    }

    @Test func withoutAPreviousSessionThereIsNoComparison() {
        let result = stats([session(daysAgo: 1, minutes: 50, sets: [set(100, 5, rpe: 8)])])
        #expect(result.averageMinutes?.previous == nil)
        #expect(result.averageRPE?.previous == nil)
        #expect(result.sessionsInPreviousPeriod == 0)
    }

    @Test func thePreviousPeriodCountsItsSessionsEvenWithoutARatedSet() {
        let result = stats([session(daysAgo: 1, sets: [set(100, 5, rpe: 8)]), session(daysAgo: 35, sets: [set(95, 5)]),
                            session(daysAgo: 36, status: .abandoned)])
        #expect(result.averageRPE == StatsComparison(value: 8, previous: nil))
        #expect(result.sessionsInPreviousPeriod == 1)
    }

    @Test func onlyCompletedStrengthSessionsCount() {
        let result = stats([session(daysAgo: 1), session(daysAgo: 2, status: .abandoned), session(daysAgo: 3, kind: .run),
                            session(daysAgo: 4, status: .inProgress)])
        #expect(result.sessionsInPeriod == 1)
    }

    // MARK: Routines

    @Test func routinesAreRankedByCountAndCappedAtFive() {
        let push = UUID(), pull = UUID(), legs = UUID()
        var sessions = [
            session(daysAgo: 1, title: "Push", routine: push), session(daysAgo: 3, title: "Push A", routine: push),
            session(daysAgo: 5, title: "Push A", routine: push),
            session(daysAgo: 2, title: "Pull", routine: pull), session(daysAgo: 4, title: "Pull", routine: pull),
            session(daysAgo: 6, title: "Legs", routine: legs),
            session(daysAgo: 7, title: "Séance libre"), session(daysAgo: 8, title: "Séance libre"),
            session(daysAgo: 9, title: "Full body"), session(daysAgo: 10, title: "Bras"), session(daysAgo: 11, title: "Mobilité")
        ]
        sessions.append(session(daysAgo: 45, title: "Push", routine: push))
        let routines = stats(sessions).routines
        // Le nom le plus récent de la routine ; à égalité, la plus récente d'abord.
        #expect(routines.map(\.name) == ["Push", "Pull", "Séance libre", "Legs", "Full body"])
        #expect(routines.map(\.sessions) == [3, 2, 2, 1, 1])
        #expect(SessionStats.maximumRoutines == 5)
    }

    // MARK: Objectifs

    @Test func goalRateAddsTheSessionsOfThePeriod() {
        let reached = session(daysAgo: 1, sets: [set(80, 10, planned: (80, 10)), set(nil, 8, on: pullUp, planned: (nil, 8))])
        let missed = session(daysAgo: 2, sets: [set(80, 9, planned: (80, 10)), set(80, 10, planned: (80, 10))])
        let outside = session(daysAgo: 40, sets: [set(80, 9, planned: (80, 10))])
        let result = stats([reached, missed, outside])
        #expect(result.goals == GoalTally(reached: 2, total: 3))
    }
}
