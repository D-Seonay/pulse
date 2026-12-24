import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The nights and sessions of the « Pourquoi » screen: the mockup night (HRV 44 for 53.66, heart rate 54 for 49, 5 h 10 of sleep,
/// score 58) on the Push of Monday November 2, which each test tweaks.
enum WhyFixture {
    static let library = ContentLibrary.bundled

    static func recovery(_ edit: (inout DailyRecovery) -> Void = { _ in }) -> DailyRecovery {
        let now = TodayClock.date("2026-11-02T08:00")
        var recovery = DailyRecovery(
            day: TodayClock.date("2026-11-02T00:00"), score: 58, category: .moderateFatigue, isEstimated: false,
            hrvScore: 59, restingHeartRateScore: 58, sleepScore: 56, sdnnMs: 44, sdnnBaselineMs: 53.66,
            restingHeartRate: 54, restingHeartRateBaseline: 49, asleepMinutes: 310, calibration: .ready,
            createdAt: now, updatedAt: now)
        edit(&recovery)
        return recovery
    }

    /// The same score, filed in its category.
    static func recovery(score: Double, _ edit: (inout DailyRecovery) -> Void = { _ in }) -> DailyRecovery {
        recovery {
            $0.score = score
            $0.category = RecoveryCategory(score: score)
            edit(&$0)
        }
    }

    /// An estimated score from a check-in, with no measurement of the night.
    static func estimated(score: Double) -> DailyRecovery {
        recovery(score: score) {
            $0.isEstimated = true
            $0.hrvScore = nil
            $0.restingHeartRateScore = nil
            $0.sleepScore = nil
            $0.sdnnMs = nil
            $0.sdnnBaselineMs = nil
            $0.restingHeartRate = nil
            $0.restingHeartRateBaseline = nil
            $0.asleepMinutes = nil
            $0.missingFactors = Factor.allCases
            $0.calibration = .calibrating(nights: 0)
        }
    }

    static func checkIn(sleep: Int, pain: Int, motivation: Int, score: Double) -> CheckIn {
        let now = TodayClock.date("2026-11-02T08:00")
        return CheckIn(day: TodayClock.date("2026-11-02T00:00"),
                       answers: CheckInAnswers(sleep: sleep, pain: pain, motivation: motivation),
                       score: score, createdAt: now, updatedAt: now)
    }

    /// The day planned by `templateID` on the date `text`: PPL 3 on Monday November 2 = Push, Tuesday = rest;
    /// runner-strength on Thursday November 5 = Intervals.
    static func plannedDay(_ templateID: String = "ppl-3", on text: String = "2026-11-02T08:00") throws -> PlannedDay {
        let now = TodayClock.date(text)
        let template = try #require(library.programTemplate(id: templateID))
        let program = ProgramAdopter(library: library).adopt(template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: now)
        return TodayPlanner.plan(program: program, on: now, calendar: TodayClock.calendar)
    }

    static func session(_ plannedDay: PlannedDay, for recovery: DailyRecovery) -> TodaySession {
        TodaySession(plannedDay: plannedDay, recovery: recovery)
    }

    /// The screen content for a score and a planned day.
    static func content(_ recovery: DailyRecovery, plannedDay: PlannedDay? = nil, checkIn: CheckIn? = nil,
                        userExercises: [UserExercise] = [], loadAdjustments: [SessionAdjustment]? = nil,
                        sleepGoalMinutes: Int = SleepGoal.defaultMinutes, runPace: RunPaceTarget? = nil,
                        progress: WhyContent.Progress = .toStart, adaptationEnabled: Bool = true) throws -> WhyContent {
        let planned = try plannedDay ?? Self.plannedDay()
        let directory = ExerciseDirectory(library: library, userExercises: userExercises)
        return WhyContent.make(recovery: recovery, session: session(planned, for: recovery), checkIn: checkIn, directory: directory,
                               loadAdjustments: loadAdjustments, progress: progress, sleepGoalMinutes: sleepGoalMinutes,
                               runPace: runPace, adaptationEnabled: adaptationEnabled, calendar: TodayClock.calendar)
    }

    /// The French name of an exercise in the bundled content.
    static func name(_ id: String) throws -> String {
        try #require(library.exercise(id: id)).name.fr
    }
}
