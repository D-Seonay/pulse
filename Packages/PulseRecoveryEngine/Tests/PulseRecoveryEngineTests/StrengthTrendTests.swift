import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

struct StrengthTrendTests {
    /// Semaines du lundi, comme l'app en français.
    private let calendar: Calendar = {
        var calendar = TestCalendar.paris
        calendar.firstWeekday = 2
        return calendar
    }()
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    /// Un lundi.
    private let origin = TestCalendar.day(2026, 1, 5)
    private let week: TimeInterval = 7 * 86_400

    private func monday(_ weeks: Int) -> Date {
        origin.addingTimeInterval(Double(weeks) * week)
    }

    /// Des points qui suivent exactement `a + b × ln(t)` aux semaines données, comptées depuis l'origine.
    private func points(a intercept: Double, b slope: Double, weeks: [Int]) -> [StrengthTrend.Point] {
        weeks.map { StrengthTrend.Point(weekStart: monday($0), oneRepMaxKg: intercept + slope * log(Double($0) + 1)) }
    }

    /// Une série faite : son type, sa charge et ses répétitions.
    private struct Lift {
        let type: SetType
        let weight: Double
        let reps: Int

        init(_ type: SetType, _ weight: Double, _ reps: Int) {
            self.type = type
            self.weight = weight
            self.reps = reps
        }
    }

    private func session(on date: Date, status: SessionStatus = .completed, exercise: ExerciseReference? = nil,
                         _ sets: [Lift]) -> WorkoutSession {
        let built = sets.enumerated().map { index, lift in
            WorkoutSet(order: index, exercise: exercise ?? bench, exerciseName: "Développé couché", setType: lift.type,
                       actualWeightKg: lift.weight, actualReps: lift.reps)
        }
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: status, title: "Séance", sets: built,
                              createdAt: date, updatedAt: date)
    }

    // MARK: - Données

    @Test func weeklyPointsKeepTheBestWorkingSetOfEachWeek() {
        let sessions = [
            session(on: monday(0).addingTimeInterval(86_400), [Lift(.warmup, 100, 5), Lift(.working, 60, 10)]),
            session(on: monday(0).addingTimeInterval(3 * 86_400), [Lift(.working, 70, 5), Lift(.failure, 80, 3)]),
            // Dégressive, plus de 12 répétitions, autre exercice, séance en cours : rien ne compte.
            session(on: monday(1), [Lift(.drop, 90, 5), Lift(.working, 80, 15)]),
            session(on: monday(1), exercise: .content(id: "squat"), [Lift(.working, 120, 5)]),
            session(on: monday(1).addingTimeInterval(86_400), status: .inProgress, [Lift(.working, 100, 5)]),
            session(on: monday(2), [Lift(.working, 65, 8)])
        ]
        let weekly = StrengthTrend.weeklyPoints(sessions: sessions, exercise: bench, calendar: calendar)
        #expect(weekly.map(\.weekStart) == [monday(0), monday(2)])
        #expect(weekly.first?.oneRepMaxKg == OneRepMax.brzycki(weightKg: 80, reps: 3))
        #expect(weekly.last?.oneRepMaxKg == OneRepMax.brzycki(weightKg: 65, reps: 8))
    }

    @Test func firstSessionIsTheEarliestWithTheExercise() {
        let sessions = [
            session(on: monday(3), [Lift(.working, 60, 8)]),
            session(on: monday(1), exercise: .content(id: "squat"), [Lift(.working, 100, 5)]),
            session(on: monday(2), [Lift(.warmup, 20, 10)])
        ]
        #expect(StrengthTrend.firstSession(sessions: sessions, exercise: bench) == monday(2))
    }

    // MARK: - Origine

    @Test func originWithoutTrainingAgeIsTheFirstSession() {
        #expect(StrengthTrend.origin(trainingAge: nil, declaredAt: nil, firstSession: monday(4), calendar: calendar) == monday(4))
    }

    @Test func originGoesBackTheFlatDurationFromTheDeclaration() throws {
        let declared = TestCalendar.day(2026, 9, 15)
        let expected = try #require(calendar.date(byAdding: .month, value: -18, to: declared))
        #expect(StrengthTrend.origin(trainingAge: .oneToTwoYears, declaredAt: declared, firstSession: declared,
                                     calendar: calendar) == expected)
    }

    @Test func originIsNeverAfterTheFirstSession() {
        let declared = TestCalendar.day(2026, 9, 15)
        let first = TestCalendar.day(2026, 3, 1)
        #expect(StrengthTrend.origin(trainingAge: .starting, declaredAt: declared, firstSession: first, calendar: calendar) == first)
    }

    // MARK: - Ajustement

    @Test func fitNeedsSixWeeksOfDataOverEightWeeks() {
        let five = points(a: 80, b: 10, weeks: [0, 2, 4, 6, 8])
        #expect(StrengthTrend.fit(five, origin: origin) == nil)
        let sixOverSeven = points(a: 80, b: 10, weeks: [0, 1, 2, 3, 4, 6])
        #expect(StrengthTrend.fit(sixOverSeven, origin: origin) == nil)
        let sixOverEight = points(a: 80, b: 10, weeks: [0, 1, 2, 3, 4, 7])
        #expect(StrengthTrend.fit(sixOverEight, origin: origin) != nil)
    }

    @Test func fitFindsTheLinearLogModel() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 80, b: 10, weeks: Array(0..<10)), origin: origin))
        #expect(abs(fit.intercept - 80) < 1e-9)
        #expect(abs(fit.slope - 10) < 1e-9)
        #expect(fit.isRising)
        #expect(abs(fit.value(at: monday(19)) - (80 + 10 * log(20))) < 1e-9)
    }

    @Test func aFallingOrFlatTrendIsStable() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 100, b: -2, weeks: Array(0..<10)), origin: origin))
        #expect(!fit.isRising)
        #expect(fit.monthlyRateKg(now: monday(10)) == 0)
        #expect(fit.projection(now: monday(10)).isEmpty)
        #expect(fit.goalDate(targetOneRepMaxKg: 120, now: monday(10)) == nil)
    }

    // MARK: - Projection

    @Test func rateIsTheSlopeTodayPerMonth() throws {
        // Un pratiquant confirmé : la pente est faible, le plafond ne joue pas.
        let fit = try #require(StrengthTrend.fit(points(a: 100, b: 5, weeks: Array(100..<112)), origin: origin))
        let now = monday(112)
        let expected = 5 / 113 * (30.44 / 7)
        #expect(abs(fit.monthlyRateKg(now: now) - expected) < 1e-9)
    }

    @Test func rateAndProjectionAreCappedAtFourPercentAMonth() throws {
        // Un débutant à la pente énorme : 40 kg × ln(t).
        let fit = try #require(StrengthTrend.fit(points(a: 60, b: 40, weeks: Array(0..<10)), origin: origin))
        let now = monday(10)
        let current = fit.value(at: now)
        #expect(abs(fit.monthlyRateKg(now: now) - current * 0.04) < 1e-9)
        let projection = fit.projection(now: now)
        #expect(projection.count == 13)
        #expect(projection.first?.weekStart == now && projection.last?.weekStart == monday(22))
        for point in projection {
            let months = point.weekStart.timeIntervalSince(now) / (30.44 * 86_400)
            #expect(point.oneRepMaxKg <= current * (1 + 0.04 * months) + 1e-9)
        }
    }

    @Test func projectionFollowsTheModelBelowTheCap() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 100, b: 5, weeks: Array(100..<112)), origin: origin))
        let now = monday(112)
        let last = try #require(fit.projection(now: now).last)
        #expect(abs(last.oneRepMaxKg - fit.value(at: monday(124))) < 1e-9)
    }

    // MARK: - Objectif à long terme

    @Test func goalAlreadyWithinReachIsToday() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 100, b: 5, weeks: Array(100..<112)), origin: origin))
        let now = monday(112)
        #expect(fit.goalDate(targetOneRepMaxKg: 90, now: now) == now)
    }

    @Test func goalDateSolvesTheModelOrTheCapWhicheverIsLater() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 60, b: 20, weeks: Array(0..<12)), origin: origin))
        let now = monday(12)
        let current = fit.value(at: now)
        let target = current + 5
        let date = try #require(fit.goalDate(targetOneRepMaxKg: target, now: now))
        let solved = origin.addingTimeInterval((exp((target - 60) / 20) - 1) * week)
        let capped = now.addingTimeInterval((target / current - 1) / 0.04 * 30.44 * 86_400)
        #expect(abs(date.timeIntervalSince(max(solved, capped))) < 1)
    }

    @Test func goalBeyondAYearHasNoDate() throws {
        let fit = try #require(StrengthTrend.fit(points(a: 100, b: 5, weeks: Array(100..<112)), origin: origin))
        #expect(fit.goalDate(targetOneRepMaxKg: 200, now: monday(112)) == nil)
    }

    @Test func goalIsReachedByTheFirstWorkingSetAfterItWasSet() {
        let goal = LongTermGoal(weightKg: 100, reps: 5, setAt: monday(2))
        let before = session(on: monday(1), [Lift(.working, 110, 6)])
        let close = session(on: monday(3), [Lift(.working, 100, 4), Lift(.warmup, 100, 5), Lift(.working, 97.5, 8)])
        let reached = session(on: monday(4), [Lift(.working, 102.5, 5)])
        let later = session(on: monday(5), [Lift(.working, 105, 5)])
        let hit = StrengthTrend.goalReachingSet(goal, sessions: [later, close, before, reached], exercise: bench)
        #expect(hit?.sessionID == reached.id && hit?.setID == reached.sets[0].id && hit?.date == monday(4))
        #expect(StrengthTrend.goalReachingSet(goal, sessions: [before, close], exercise: bench) == nil)
    }

    /// Seules les séries de travail et à l'échec atteignent l'objectif, comme pour la tendance : ni dégressive, ni échauffement.
    @Test func aDropSetDoesNotReachTheGoal() {
        let goal = LongTermGoal(weightKg: 100, reps: 5, setAt: monday(2))
        let dropped = session(on: monday(3), [Lift(.drop, 100, 6), Lift(.warmup, 100, 5)])
        #expect(StrengthTrend.goalReachingSet(goal, sessions: [dropped], exercise: bench) == nil)
        let failed = session(on: monday(4), [Lift(.failure, 100, 5)])
        #expect(StrengthTrend.goalReachingSet(goal, sessions: [dropped, failed], exercise: bench)?.sessionID == failed.id)
    }
}
