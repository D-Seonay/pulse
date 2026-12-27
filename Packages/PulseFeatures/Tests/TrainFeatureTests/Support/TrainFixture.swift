// swiftlint:disable force_unwrapping
import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
@testable import TrainFeature

/// Gregorian calendar Europe/Paris in French; Monday November 2, 2026, 9:00.
enum TrainClock {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    /// A day of November 2026.
    static func date(day: Int, hour: Int) -> Date {
        date(month: 11, day: day, hour: hour)
    }

    static func date(month: Int, day: Int, hour: Int) -> Date {
        let start = calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: start)!
    }
}

/// A set to record in a test session.
struct LoggedSet {
    var weightKg: Double
    var reps: Int
    var type: SetType = .working
    var rpe: Double?
}

/// The fakes of the Session tab and the environment built on them.
@MainActor
struct TrainFixture {
    let profiles: any ProfileRepository
    let programs = InMemoryProgramRepository()
    /// The rows of the dated week: a moved or removed day is written there.
    let scheduled = InMemoryScheduledDayRepository(calendar: TrainClock.calendar)
    let recovery = InMemoryRecoveryRepository(calendar: TrainClock.calendar)
    /// The pain episodes over the year (#245): the environment reads them through its `PainService`.
    let painEpisodes = InMemoryPainEpisodeRepository()
    /// What the environment counts for the anonymous usage statistics, kept in memory.
    let analytics = RecordingAnalytics()
    let environment: TrainEnvironment
    let activeSession: ActiveSessionService
    /// The photo service, on an in-memory repository; the environment only receives it with `withPhotos`.
    let photos: SessionPhotoService
    let now: Date

    /// `healthWriter` plugs the write to Apple Health into the active session; without it, it is unavailable.
    init(profiles: any ProfileRepository = InMemoryProfileRepository(), now: Date = TrainClock.date(day: 2, hour: 9),
         exerciseSettings: any ExerciseSettingsRepository = InMemoryExerciseSettingsRepository(),
         healthWriter: StubWorkoutHealthWriter? = nil, withPhotos: Bool = false) {
        self.profiles = profiles
        self.now = now
        let library = ContentLibrary.bundled
        let calendar = TrainClock.calendar
        let workouts = InMemoryWorkoutRepository()
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let clock: @Sendable () -> Date = { now }
        let photos = SessionPhotoService(repository: InMemorySessionPhotoRepository(), timeZone: .gmt, now: clock)
        self.photos = photos
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises,
                                     library: library, now: clock)
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: clock)
        activeSession = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: exerciseSettings,
            userExercises: userExercises, records: records, library: library, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: clock,
            health: healthWriter.map { HealthWorkoutExporter(
                writer: $0, workouts: workouts, profiles: profiles, measurements: InMemoryBodyMeasurementRepository(),
                calendar: calendar) })
        environment = TrainEnvironment(
            profiles: profiles, programs: programs, recovery: recovery, workouts: workouts, userExercises: userExercises,
            exerciseSettings: exerciseSettings, personalRecords: personalRecords, records: records,
            importer: importer, library: library, activeSession: activeSession, scheduledDays: scheduled, calendar: calendar,
            now: clock, sessionPhotos: withPhotos ? photos : nil,
            pains: PainService(repository: painEpisodes, library: library, calendar: calendar, now: clock), analytics: analytics)
    }

    /// Saves `program` and makes it active.
    func activate(_ program: Program) async throws {
        try await programs.save(program)
        try await profiles.save(UserProfile(firstName: "Mathéo", onboardingCompletedAt: now, activeProgramID: program.id,
                                            createdAt: now, updatedAt: now))
    }

    /// A score recorded for today, with « Séance d'origine » chosen if `originalChosen`.
    func scoreToday(_ category: RecoveryCategory, originalChosen: Bool? = nil) async throws {
        try await recovery.save(DailyRecovery(
            day: TrainClock.calendar.startOfDay(for: now), score: 72, category: category, isEstimated: false,
            calibration: .ready, originalSessionChosen: originalChosen, createdAt: now, updatedAt: now))
    }

    /// Records today's check-in, with `pain` at « Courbatures et douleurs » (0 « Douleur aiguë » to 4).
    func checkInToday(pain: Int) async throws {
        let answers = CheckInAnswers(sleep: 4, pain: pain, motivation: 4)
        try await recovery.save(CheckIn(day: TrainClock.calendar.startOfDay(for: now), answers: answers,
                                        score: CheckInScorer.score(answers), createdAt: now, updatedAt: now))
    }

    /// Records an active pain episode on `area`, started today.
    func reportPain(_ area: PainArea, intensity: PainIntensity = .pain) async throws {
        try await painEpisodes.save(PainEpisode(area: area, intensity: intensity, startedAt: now, createdAt: now, updatedAt: now))
    }

    /// Saves a profile whose painful areas are `painAreas`.
    func saveProfile(painAreas: [PainArea] = []) async throws {
        try await profiles.save(UserProfile(firstName: "Mathéo", painAreas: painAreas, onboardingCompletedAt: now,
                                            createdAt: now, updatedAt: now))
    }

    /// Saves a finished strength session with these sets of a single exercise, in order; returns the session.
    @discardableResult
    func log(_ exercise: ExerciseReference = .content(id: "bench-press-barbell"), on date: Date, sets: [LoggedSet],
             status: SessionStatus = .completed, title: String = "Séance",
             source: SessionSource = .pulse) async throws -> WorkoutSession {
        let workoutSets = sets.enumerated().map { index, set in
            WorkoutSet(order: index, exercise: exercise, exerciseName: "Exercice", setType: set.type,
                       actualWeightKg: set.weightKg, actualReps: set.reps, rpe: set.rpe, completedAt: date)
        }
        let session = WorkoutSession(startedAt: date, endedAt: date.addingTimeInterval(3_600), kind: .strength, source: source,
                                     status: status, title: title, sets: workoutSets, createdAt: date, updatedAt: date)
        try await environment.workouts.save(session)
        return session
    }

    /// Saves the custom exercise `exercise`.
    func store(_ exercise: UserExercise) async throws {
        try await environment.userExercises.save(exercise)
    }
}
// swiftlint:enable force_unwrapping
