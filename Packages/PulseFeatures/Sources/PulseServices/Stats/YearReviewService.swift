import Foundation
import PulseContent
import PulseDomain

/// Reads the repositories for the year recap (« Ton année avec Pulse ») and hands the computation to `YearReview.make`.
/// Nothing is stored: a corrected or imported session shows up at the next opening.
public struct YearReviewService: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let recoveries: any RecoveryRepository
    let userExercises: any UserExerciseRepository
    let library: ContentLibrary
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// The fitness age at both ends of the year; `nil`: the row never appears.
    let fitnessAge: FitnessAgeService?

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, workouts: any WorkoutRepository,
                recoveries: any RecoveryRepository, userExercises: any UserExerciseRepository, library: ContentLibrary,
                calendar: Calendar, now: @escaping @Sendable () -> Date, fitnessAge: FitnessAgeService? = nil) {
        self.profiles = profiles
        self.programs = programs
        self.workouts = workouts
        self.recoveries = recoveries
        self.userExercises = userExercises
        self.library = library
        self.calendar = calendar
        self.now = now
        self.fitnessAge = fitnessAge
    }

    /// The announcement of the Stats card: the current year in December, the previous one in January; `nil` in other months or
    /// under the session threshold.
    public func statsSummary() async throws -> YearReviewSummary? {
        guard let year = YearReviewCalendar.statsYear(now: now(), calendar: calendar) else { return nil }
        return try await summaries(of: [year]).first
    }

    /// The announcement of the Profile row: the first of the `YearReviewCalendar.profileYears` years that passes the threshold.
    public func profileSummary() async throws -> YearReviewSummary? {
        try await summaries(of: YearReviewCalendar.profileYears(now: now(), calendar: calendar)).first
    }

    /// The recap of `year`; `nil` under the session threshold.
    public func review(year: Int) async throws -> YearReview? {
        let now = now()
        guard let interval = YearReviewCalendar.interval(year: year, calendar: calendar) else { return nil }
        // The whole history up to the end of the year: records are compared with what comes before, and the first session says
        // whether the year starts midway.
        let sessions = try await workouts.sessions(from: .distantPast, to: interval.end)
        guard let summary = YearReview.summary(year: year, sessions: sessions, now: now, calendar: calendar) else { return nil }
        let scores = try await recoveries.dailyRecoveries(from: interval.start, to: interval.end)
        let profile = try await profiles.load()
        var program: Program?
        if let id = profile?.activeProgramID { program = try await programs.program(id: id) }
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let end = YearReview.lastDay(of: interval, now: now, calendar: calendar)
        return YearReview.make(year: year, sessions: sessions, recoveries: scores, directory: directory,
                               weeklyTarget: WeekStreak.target(program: program, profile: profile),
                               fitnessAge: await fitnessAgeChange(start: summary.start, end: end), now: now, calendar: calendar,
                               breaks: profile?.trainingBreaks ?? [])
    }

    private func summaries(of years: [Int]) async throws -> [YearReviewSummary] {
        let now = now()
        guard let last = years.compactMap({ YearReviewCalendar.interval(year: $0, calendar: calendar)?.end }).max() else { return [] }
        let sessions = try await workouts.sessions(from: .distantPast, to: last)
        return years.compactMap { YearReview.summary(year: $0, sessions: sessions, now: now, calendar: calendar) }
    }

    /// The fitness age 90 days after the start of the period and at its end; `nil` as soon as one of the two is missing.
    private func fitnessAgeChange(start: Date, end: Date) async -> YearFitnessAgeChange? {
        guard let fitnessAge, let dates = YearReview.fitnessAgeDates(start: start, end: end, calendar: calendar),
              let estimates = await fitnessAge.estimates(at: [dates.then, dates.now]), estimates.count == 2,
              let then = estimates[0], let now = estimates[1] else { return nil }
        return YearFitnessAgeChange(then: then.age, thenDate: dates.then, now: now.age, nowDate: dates.now)
    }
}
