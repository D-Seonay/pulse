// swiftlint:disable force_unwrapping
import Foundation
@testable import LiveSessionFeature
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Synchronization
import TrainFeature

/// Gregorian calendar for Europe/Paris in French, and local Paris dates.
enum LiveClock {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    /// `"2026-11-02T08:00"` read as Paris time.
    static func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: text)!
    }
}

/// A clock the test can advance.
final class MutableClock: Sendable {
    private let value: Mutex<Date>

    init(_ text: String) {
        value = Mutex(LiveClock.date(text))
    }

    var now: Date { value.withLock { $0 } }

    func set(_ text: String) {
        value.withLock { $0 = LiveClock.date(text) }
    }

    func set(_ date: Date) {
        value.withLock { $0 = date }
    }

    func advance(by seconds: TimeInterval) {
        value.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// Counts the haptic feedbacks requested by the model.
@MainActor
final class HapticLog {
    var light = 0
    var validation = 0
    var restEnded = 0
    var exerciseDone = 0
    var sessionDone = 0
    var tick = 0
    var soft = 0

    var haptics: LiveSessionHaptics {
        LiveSessionHaptics(light: { [self] in light += 1 }, validation: { [self] in validation += 1 },
                           restEnded: { [self] in restEnded += 1 }, exerciseDone: { [self] in exerciseDone += 1 },
                           sessionDone: { [self] in sessionDone += 1 }, tick: { [self] in tick += 1 },
                           soft: { [self] in soft += 1 })
    }
}

/// Counts the sounds requested by the model; `voiceOverRunning` acts as if VoiceOver were on.
@MainActor
final class SoundLog {
    var restEnded = 0
    var restEndedAfterAnnouncement = 0
    var tick = 0
    var record = 0
    var voiceOverRunning = false

    var sounds: LiveSessionSounds {
        LiveSessionSounds(restEnded: { [self] in restEnded += 1 },
                          restEndedAfterAnnouncement: { [self] in restEndedAfterAnnouncement += 1 },
                          tick: { [self] in tick += 1 }, isVoiceOverRunning: { [self] in voiceOverRunning },
                          record: { [self] in record += 1 })
    }
}

/// What the full-screen rest timer asked of the phone (`true` on open, `false` on close), and the « Repos en plein écran
/// automatiquement » setting that the test chooses.
@MainActor
final class RestScreenLog {
    var presented: [Bool] = []
    var opensAutomatically = false

    var control: RestScreenControl {
        RestScreenControl(setPresented: { [self] in presented.append($0) }, opensAutomatically: { [self] in opensAutomatically })
    }
}

/// A real `ActiveSessionService` on in-memory repositories, and the live session environment built on it.
@MainActor
struct LiveFixture {
    static let bench = ExerciseReference.content(id: "bench-press-barbell")
    static let pecDeck = ExerciseReference.content(id: "pec-deck-machine")
    static let plank = ExerciseReference.content(id: "plank")

    let clock = MutableClock("2026-11-02T08:00")
    let workouts = InMemoryWorkoutRepository()
    let notifier = StubRestTimerNotifier()
    let activity = StubSessionActivityController()
    let authorizer: StubNotificationAuthorizer
    let service: ActiveSessionService
    /// The exercise settings, shared by the session and the Session tab as in the app.
    let settings: InMemoryExerciseSettingsRepository
    let environment: LiveSessionEnvironment
    let haptics = HapticLog()
    let sounds = SoundLog()
    /// The rest-end sound settings, by default: sound on, 3-2-1 beeps off.
    let soundPreferences = InMemoryRestSoundPreferencesStore()
    let restScreen: RestScreenLog
    /// The photo service, on an in-memory repository; the environment only gets it with `withPhotos`.
    let photos: SessionPhotoService

    /// `healthWriter` plugs in the write to Apple Health; without it, writing is unavailable.
    init(notificationsGranted: Bool = true, store: any ActiveSessionStore = InMemoryActiveSessionStore(),
         healthWriter: StubWorkoutHealthWriter? = nil, withPhotos: Bool = false) {
        let clock = clock
        let now: @Sendable () -> Date = { clock.now }
        let settings = InMemoryExerciseSettingsRepository()
        self.settings = settings
        let library = ContentLibrary.bundled
        let calendar = LiveClock.calendar
        let profiles = InMemoryProfileRepository()
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises,
                                     library: library, now: now)
        let workouts = workouts
        let photos = SessionPhotoService(repository: InMemorySessionPhotoRepository(), timeZone: .gmt, now: now)
        self.photos = photos
        let health = healthWriter.map { HealthWorkoutExporter(
            writer: $0, workouts: workouts, profiles: profiles, measurements: InMemoryBodyMeasurementRepository(),
            calendar: calendar) }
        service = ActiveSessionService(store: store, workouts: workouts, profiles: profiles,
                                       settings: settings, userExercises: userExercises,
                                       records: records, library: library, restNotifier: notifier, activity: activity,
                                       calendar: calendar, now: now, health: health)
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: now)
        let train = TrainEnvironment(
            profiles: profiles, programs: InMemoryProgramRepository(), recovery: InMemoryRecoveryRepository(calendar: calendar),
            workouts: workouts, userExercises: userExercises, exerciseSettings: settings,
            personalRecords: personalRecords, records: records, importer: importer, library: library,
            activeSession: service, calendar: calendar, now: now,
            sessionPhotos: withPhotos ? photos : nil)
        authorizer = StubNotificationAuthorizer(granted: notificationsGranted)
        let restScreen = RestScreenLog()
        self.restScreen = restScreen
        environment = LiveSessionEnvironment(service: service, train: train, notifications: authorizer, calendar: calendar,
                                             now: now, restScreen: restScreen.control,
                                             soundPreferences: soundPreferences)
    }

    /// Bench (3 sets of 8 to 12, rest 120 s) then pec deck (2 sets, rest 60 s).
    static let pushLaunch = SessionLaunch(
        title: "Push",
        day: RoutineDay(order: 0, name: "Push", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: bench, sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 120),
            RoutineExercise(order: 1, exercise: pecDeck, sets: 2, repsMin: 10, repsMax: 15, targetRPE: 8, restSeconds: 60)
        ]),
        policy: ProgressionPolicy(allowsIncrease: true))

    /// A push-up and plank session: one plank, measured in seconds.
    static let plankLaunch = SessionLaunch(
        title: "Gainage",
        day: RoutineDay(order: 0, name: "Gainage", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: plank, sets: 2, repsMin: 30, repsMax: 45, targetRPE: 8, restSeconds: 60)
        ]),
        policy: ProgressionPolicy(allowsIncrease: true))

    /// Last week's bench: 60 × 12, 70 × 5, 70 × 5.
    func seedBenchHistory() async throws {
        let day = LiveClock.date("2026-10-26T08:00")
        let sets = [(60.0, 12), (70.0, 5), (70.0, 5)].enumerated().map { index, entry in
            WorkoutSet(order: index, exercise: Self.bench, exerciseName: "Bench", setType: .working, actualWeightKg: entry.0,
                       actualReps: entry.1)
        }
        try await workouts.save(WorkoutSession(startedAt: day, kind: .strength, source: .pulse, status: .completed, title: "Push",
                                               sets: sets, createdAt: day, updatedAt: day))
    }

    /// A model on a session already started with `launch`.
    func startedModel(_ launch: SessionLaunch = pushLaunch) async throws -> LiveSessionModel {
        let session = try await service.start(launch)
        return LiveSessionModel(session: session, environment: environment, haptics: haptics.haptics, sounds: sounds.sounds)
    }

    func coordinator() -> LiveSessionCoordinator {
        LiveSessionCoordinator(environment: environment)
    }
}
// swiftlint:enable force_unwrapping
