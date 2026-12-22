import Foundation
import PulseContent
import PulseDomain

/// Lit les dépôts pour le bilan de l'année (« Ton année avec Pulse ») et confie le calcul à `YearReview.make`. Rien n'est
/// stocké : une séance corrigée ou importée se retrouve à la prochaine ouverture.
public struct YearReviewService: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let recoveries: any RecoveryRepository
    let userExercises: any UserExerciseRepository
    let library: ContentLibrary
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// L'âge de forme aux deux bouts de l'année ; `nil` : la ligne n'apparaît jamais.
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

    /// L'annonce de la carte de Stats : en décembre l'année en cours, en janvier la précédente ; `nil` les autres mois ou sous
    /// le seuil de séances.
    public func statsSummary() async throws -> YearReviewSummary? {
        guard let year = YearReviewCalendar.statsYear(now: now(), calendar: calendar) else { return nil }
        return try await summaries(of: [year]).first
    }

    /// L'annonce de la ligne du Profil : la première des années de `YearReviewCalendar.profileYears` qui passe le seuil.
    public func profileSummary() async throws -> YearReviewSummary? {
        try await summaries(of: YearReviewCalendar.profileYears(now: now(), calendar: calendar)).first
    }

    /// Le bilan de `year` ; `nil` sous le seuil de séances.
    public func review(year: Int) async throws -> YearReview? {
        let now = now()
        guard let interval = YearReviewCalendar.interval(year: year, calendar: calendar) else { return nil }
        // Tout l'historique jusqu'à la fin de l'année : les records se comparent à ce qui précède, et la première séance dit si
        // l'année commence en cours de route.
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

    /// L'âge de forme 90 jours après le début de la période et à sa fin ; `nil` dès qu'un des deux manque.
    private func fitnessAgeChange(start: Date, end: Date) async -> YearFitnessAgeChange? {
        guard let fitnessAge, let dates = YearReview.fitnessAgeDates(start: start, end: end, calendar: calendar),
              let estimates = await fitnessAge.estimates(at: [dates.then, dates.now]), estimates.count == 2,
              let then = estimates[0], let now = estimates[1] else { return nil }
        return YearFitnessAgeChange(then: then.age, thenDate: dates.then, now: now.age, nowDate: dates.now)
    }
}
