import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Le sommeil fini après midi (travail de nuit) et la semaine de la tendance (#216).
@Suite struct NightWorkAndTrendWeekTests {
    let day = TestCalendar.day(2026, 11, 20)
    let next = TestCalendar.day(2026, 11, 21)
    let d = TestCalendar.date
    let calendar = TestCalendar.paris

    /// Couché à 7 h après une nuit de travail, levé à 14 h : les phases finies après midi continuent le même sommeil, elles
    /// appartiennent à la nuit du jour, et à elle seule.
    @Test func sleepRunningPastNoonStaysInTheNightOfTheDay() {
        let sleep = [SleepInterval(start: d(2026, 11, 20, 7, 0), end: d(2026, 11, 20, 9, 0), stage: .core),
                     .init(start: d(2026, 11, 20, 9, 0), end: d(2026, 11, 20, 11, 30), stage: .deep),
                     .init(start: d(2026, 11, 20, 11, 30), end: d(2026, 11, 20, 12, 30), stage: .rem),
                     .init(start: d(2026, 11, 20, 12, 30), end: d(2026, 11, 20, 12, 40), stage: .awake),
                     .init(start: d(2026, 11, 20, 12, 40), end: d(2026, 11, 20, 14, 0), stage: .core)]
        let retained = NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar)
        #expect(retained == sleep.filter { $0.stage != .awake })
        let night = NightAggregator(calendar: calendar).night(for: day, sdnn: [], restingHeartRate: [], sleep: sleep)
        #expect(night.sleep?.asleepMinutes == 410)
        #expect(NightSleepBuilder(calendar: calendar).night(for: day, sleep: sleep)?.wokeUp == d(2026, 11, 20, 14, 0))
        #expect(NightWindow.retainedAsleep(for: next, in: sleep, calendar: calendar).isEmpty)
    }

    /// Une nuit ordinaire suivie d'une sieste l'après-midi : la sieste, à plus d'une heure du réveil, ne rejoint pas la nuit ; le
    /// score du matin ne bouge pas dans la journée.
    @Test func anAfternoonNapStaysOutOfTheNight() {
        let nightSleep = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .core)]
        let nap = SleepInterval(start: d(2026, 11, 20, 14, 0), end: d(2026, 11, 20, 15, 0), stage: .core)
        #expect(NightWindow.retainedAsleep(for: day, in: nightSleep + [nap], calendar: calendar) == nightSleep)
        // Une grasse matinée finie à 11 h 30 puis une sieste à 13 h : plus d'une heure d'écart, deux sommeils.
        let lateMorning = [SleepInterval(start: d(2026, 11, 20, 2, 0), end: d(2026, 11, 20, 11, 30), stage: .core)]
        let earlyNap = SleepInterval(start: d(2026, 11, 20, 13, 0), end: d(2026, 11, 20, 13, 40), stage: .core)
        #expect(NightWindow.retainedAsleep(for: day, in: lateMorning + [earlyNap], calendar: calendar) == lateMorning)
    }

    /// Le sommeil qui se prolonge jusqu'à 18 h et au-delà reste coupé là où commence la fenêtre de la nuit suivante : aucun
    /// intervalle ne compte dans deux nuits.
    @Test func noIntervalBelongsToTwoNights() {
        let sleep = [SleepInterval(start: d(2026, 11, 20, 10, 0), end: d(2026, 11, 20, 11, 45), stage: .core),
                     .init(start: d(2026, 11, 20, 11, 45), end: d(2026, 11, 20, 17, 30), stage: .deep),
                     .init(start: d(2026, 11, 20, 17, 30), end: d(2026, 11, 20, 18, 30), stage: .core)]
        let today = NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar)
        let tomorrow = NightWindow.retainedAsleep(for: next, in: sleep, calendar: calendar)
        #expect(today == Array(sleep[0...1]))
        #expect(tomorrow == [sleep[2]])
    }

    /// Un sommeil sans phases, en un seul intervalle (iPhone seul) : commencé dans la fenêtre de la nuit et fini après midi, il
    /// appartient à la nuit du jour, et à elle seule.
    @Test func aSingleIntervalRunningPastNoonBelongsToTheDay() {
        for (start, end) in [(d(2026, 11, 20, 7, 0), d(2026, 11, 20, 14, 0)), (d(2026, 11, 19, 23, 0), d(2026, 11, 20, 12, 30))] {
            let sleep = [SleepInterval(start: start, end: end, stage: .asleepUnspecified)]
            #expect(NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar) == sleep)
            #expect(NightWindow.retainedAsleep(for: next, in: sleep, calendar: calendar).isEmpty)
            let night = NightAggregator(calendar: calendar).night(for: day, sdnn: [], restingHeartRate: [], sleep: sleep)
            #expect(night.sleep?.asleepMinutes == Int(end.timeIntervalSince(start) / 60))
        }
        // Commencé après midi, ou fini à 18 h et au-delà : pas la nuit du jour.
        let afternoon = [SleepInterval(start: d(2026, 11, 20, 12, 30), end: d(2026, 11, 20, 17, 0), stage: .asleepUnspecified)]
        #expect(NightWindow.retainedAsleep(for: day, in: afternoon, calendar: calendar).isEmpty)
        let long = [SleepInterval(start: d(2026, 11, 20, 9, 0), end: d(2026, 11, 20, 18, 30), stage: .asleepUnspecified)]
        #expect(NightWindow.retainedAsleep(for: day, in: long, calendar: calendar).isEmpty)
    }

    /// Une nuit ordinaire puis une sieste commencée avant midi, plus d'une heure après le réveil : la sieste reste hors de la
    /// nuit, le total de la nuit ne bouge pas.
    @Test func aLateMorningNapAfterAnOrdinaryNightStaysOut() {
        let nightSleep = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]
        let nap = SleepInterval(start: d(2026, 11, 20, 11, 30), end: d(2026, 11, 20, 12, 30), stage: .asleepUnspecified)
        #expect(NightWindow.retainedAsleep(for: day, in: nightSleep + [nap], calendar: calendar) == nightSleep)
        let night = NightAggregator(calendar: calendar).night(for: day, sdnn: [], restingHeartRate: [], sleep: nightSleep + [nap])
        #expect(night.sleep?.asleepMinutes == 480)
    }

    // MARK: - Semaine de la tendance

    private let bench = ExerciseReference.content(id: "bench-press-barbell")

    private func session(on date: Date, weight: Double) -> WorkoutSession {
        let set = WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .working,
                             actualWeightKg: weight, actualReps: 5)
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Séance", sets: [set],
                              createdAt: date, updatedAt: date)
    }

    /// Un calendrier américain commence sa semaine le dimanche : les semaines de la tendance restent du lundi au dimanche,
    /// comme la série et le planning. Samedi 21 et dimanche 22 novembre 2026 : la même semaine ; lundi 23 : la suivante.
    @Test func trendWeeksRunMondayToSundayWhateverTheCalendar() {
        var american = Calendar(identifier: .gregorian)
        american.timeZone = calendar.timeZone
        american.locale = Locale(identifier: "en_US")
        #expect(american.firstWeekday == 1)
        var french = calendar
        french.firstWeekday = 2
        let sessions = [session(on: d(2026, 11, 21, 10, 0), weight: 80), session(on: d(2026, 11, 22, 10, 0), weight: 90),
                        session(on: d(2026, 11, 23, 10, 0), weight: 85)]
        let weekly = StrengthTrend.weeklyPoints(sessions: sessions, exercise: bench, calendar: american)
        #expect(weekly.map(\.weekStart) == [TestCalendar.day(2026, 11, 16), TestCalendar.day(2026, 11, 23)])
        #expect(weekly.first?.oneRepMaxKg == OneRepMax.brzycki(weightKg: 90, reps: 5))
        // Avec un calendrier qui commence déjà le lundi, rien ne change.
        #expect(weekly == StrengthTrend.weeklyPoints(sessions: sessions, exercise: bench, calendar: french))
    }
}
