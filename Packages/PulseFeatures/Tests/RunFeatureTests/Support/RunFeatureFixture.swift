import Foundation
import PulseDomain
import PulseServices
@testable import RunFeature
import Synchronization

/// Gregorian Europe/Paris calendar in French, and local Paris dates.
enum RunTestClock {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        // swiftlint:disable:next force_unwrapping
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    /// `"2026-11-24T07:00"` read in Paris time.
    static func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        // swiftlint:disable:next force_unwrapping
        return formatter.date(from: text)!
    }
}

/// A clock the test advances.
final class RunMutableClock: Sendable {
    private let value: Mutex<Date>

    init(_ date: Date) {
        value = Mutex(date)
    }

    var now: Date { value.withLock { $0 } }

    func advance(minutes: Double) {
        value.withLock { $0 = $0.addingTimeInterval(minutes * 60) }
    }
}

/// A real `RunSessionService` on the domain fakes and in-memory repositories, and the coordinator built on it.
@MainActor
struct RunFeatureFixture {
    nonisolated static let start = RunTestClock.date("2026-11-24T07:00")

    let clock = RunMutableClock(Self.start)
    let recorder: StubRunWorkoutRecorder
    let location: StubRunLocationTracker
    let drafts: InMemoryRunDraftStore
    let workouts = InMemoryWorkoutRepository()
    let tracks = InMemoryRunTrackRepository()
    let preferences = InMemoryRunPreferencesStore()
    let service: RunSessionService
    let strengthActive: Bool
    /// The photo service, on an in-memory repository; the environment only gets it with `withPhotos`.
    let photos: SessionPhotoService
    let withPhotos: Bool

    init(recorder: StubRunWorkoutRecorder = StubRunWorkoutRecorder(),
         location: StubRunLocationTracker = StubRunLocationTracker(), draft: RunDraft? = nil, strengthActive: Bool = false,
         withPhotos: Bool = false) {
        self.withPhotos = withPhotos
        self.recorder = recorder
        self.location = location
        self.strengthActive = strengthActive
        drafts = InMemoryRunDraftStore(draft)
        let clock = clock
        photos = SessionPhotoService(repository: InMemorySessionPhotoRepository(), timeZone: .gmt, now: { clock.now })
        service = RunSessionService(
            recorder: recorder, location: location, announcer: StubRunAnnouncer(), activity: StubRunActivityController(),
            reminders: StubRunReminderScheduler(), drafts: drafts, workouts: workouts, tracks: tracks,
            profiles: InMemoryProfileRepository(), preferences: preferences, spokenText: RunText.spokenText(for:),
            now: { clock.now }, calendar: RunTestClock.calendar,
            keepAliveTicks: { _ in AsyncStream { $0.finish() } })
    }

    var environment: RunEnvironment {
        let strengthActive = strengthActive
        let clock = clock
        return RunEnvironment(
            service: service, tracks: tracks, preferences: preferences, isStrengthSessionActive: { strengthActive },
            now: { clock.now }, calendar: RunTestClock.calendar, sessionPhotos: withPhotos ? photos : nil)
    }

    func coordinator() -> RunCoordinator {
        RunCoordinator(environment: environment)
    }

    /// A run draft left by a previous process: a few points north of the start.
    static func interruptedDraft() -> RunDraft {
        let points = (0..<60).map { second in
            RunTrackPoint(timestamp: start.addingTimeInterval(Double(second)), latitude: 48.8566 + Double(second) * 3 / 111_320,
                          longitude: 2.3522, horizontalAccuracy: 5)
        }
        return RunDraft(sessionID: UUID(), launch: .free(), startedAt: start, points: points,
                        updatedAt: points.last?.timestamp ?? start)
    }
}
