import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Sleep ending after noon (night work) and the trend week (#216).
@Suite struct NightWorkAndTrendWeekTests {
    let day = TestCalendar.day(2026, 11, 20)
    let next = TestCalendar.day(2026, 11, 21)
    let d = TestCalendar.date
    let calendar = TestCalendar.paris

    /// In bed at 07:00 after a night of work, up at 14:00: the stages ending after noon continue the same sleep, they belong
    /// to the day's night, and to it alone.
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

    /// An ordinary night followed by an afternoon nap: the nap, more than an hour after waking, does not join the night; the
    /// morning score does not move during the day.
    @Test func anAfternoonNapStaysOutOfTheNight() {
        let nightSleep = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .core)]
        let nap = SleepInterval(start: d(2026, 11, 20, 14, 0), end: d(2026, 11, 20, 15, 0), stage: .core)
        #expect(NightWindow.retainedAsleep(for: day, in: nightSleep + [nap], calendar: calendar) == nightSleep)
        // A lie-in ending at 11:30 then a nap at 13:00: more than an hour apart, two sleeps.
        let lateMorning = [SleepInterval(start: d(2026, 11, 20, 2, 0), end: d(2026, 11, 20, 11, 30), stage: .core)]
        let earlyNap = SleepInterval(start: d(2026, 11, 20, 13, 0), end: d(2026, 11, 20, 13, 40), stage: .core)
        #expect(NightWindow.retainedAsleep(for: day, in: lateMorning + [earlyNap], calendar: calendar) == lateMorning)
    }

    /// Sleep that extends to 18:00 and beyond stays cut where the next night's window begins: no
    /// interval counts in two nights.
    @Test func noIntervalBelongsToTwoNights() {
        let sleep = [SleepInterval(start: d(2026, 11, 20, 10, 0), end: d(2026, 11, 20, 11, 45), stage: .core),
                     .init(start: d(2026, 11, 20, 11, 45), end: d(2026, 11, 20, 17, 30), stage: .deep),
                     .init(start: d(2026, 11, 20, 17, 30), end: d(2026, 11, 20, 18, 30), stage: .core)]
        let today = NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar)
        let tomorrow = NightWindow.retainedAsleep(for: next, in: sleep, calendar: calendar)
        #expect(today == Array(sleep[0...1]))
        #expect(tomorrow == [sleep[2]])
    }

    /// A sleep without stages, in a single interval (iPhone only): started in the night window and ended after noon, it
    /// belongs to the day's night, and to it alone.
    @Test func aSingleIntervalRunningPastNoonBelongsToTheDay() {
        for (start, end) in [(d(2026, 11, 20, 7, 0), d(2026, 11, 20, 14, 0)), (d(2026, 11, 19, 23, 0), d(2026, 11, 20, 12, 30))] {
            let sleep = [SleepInterval(start: start, end: end, stage: .asleepUnspecified)]
            #expect(NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar) == sleep)
            #expect(NightWindow.retainedAsleep(for: next, in: sleep, calendar: calendar).isEmpty)
            let night = NightAggregator(calendar: calendar).night(for: day, sdnn: [], restingHeartRate: [], sleep: sleep)
            #expect(night.sleep?.asleepMinutes == Int(end.timeIntervalSince(start) / 60))
        }
        // Started after noon, or ended at 18:00 and beyond: not the day's night.
        let afternoon = [SleepInterval(start: d(2026, 11, 20, 12, 30), end: d(2026, 11, 20, 17, 0), stage: .asleepUnspecified)]
        #expect(NightWindow.retainedAsleep(for: day, in: afternoon, calendar: calendar).isEmpty)
        let long = [SleepInterval(start: d(2026, 11, 20, 9, 0), end: d(2026, 11, 20, 18, 30), stage: .asleepUnspecified)]
        #expect(NightWindow.retainedAsleep(for: day, in: long, calendar: calendar).isEmpty)
    }

    /// An ordinary night then a nap started before noon, more than an hour after waking: the nap stays out of the
    /// night, the night's total does not move.
    @Test func aLateMorningNapAfterAnOrdinaryNightStaysOut() {
        let nightSleep = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]
        let nap = SleepInterval(start: d(2026, 11, 20, 11, 30), end: d(2026, 11, 20, 12, 30), stage: .asleepUnspecified)
        #expect(NightWindow.retainedAsleep(for: day, in: nightSleep + [nap], calendar: calendar) == nightSleep)
        let night = NightAggregator(calendar: calendar).night(for: day, sdnn: [], restingHeartRate: [], sleep: nightSleep + [nap])
        #expect(night.sleep?.asleepMinutes == 480)
    }

    // MARK: - Trend week

    private let bench = ExerciseReference.content(id: "bench-press-barbell")

    private func session(on date: Date, weight: Double) -> WorkoutSession {
        let set = WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .working,
                             actualWeightKg: weight, actualReps: 5)
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Séance", sets: [set],
                              createdAt: date, updatedAt: date)
    }

    /// A US calendar starts its week on Sunday: the trend weeks stay Monday to Sunday, like the streak and Planning.
    /// Saturday 21 and Sunday 22 November 2026: the same week; Monday 23: the next one.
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
        // With a calendar that already starts on Monday, nothing changes.
        #expect(weekly == StrengthTrend.weeklyPoints(sessions: sessions, exercise: bench, calendar: french))
    }
}
