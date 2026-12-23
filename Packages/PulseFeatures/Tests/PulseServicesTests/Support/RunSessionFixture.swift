import Foundation
import PulseDomain
import Synchronization
import Testing

@testable import PulseServices

/// A draft that delegates to `InMemoryRunDraftStore` and counts the writes.
actor CountingRunDraftStore: RunDraftStore {
    private let inner: InMemoryRunDraftStore
    private(set) var saveCount = 0
    /// The next write waits at this gate, before writing.
    private var heldAt: Gate?

    init(_ draft: RunDraft? = nil) {
        inner = InMemoryRunDraftStore(draft)
    }

    /// Suspends the next write (only one) until `gate.open()`, to replay a precise interleaving.
    func holdNextSave(at gate: Gate) {
        heldAt = gate
    }

    func load() async throws -> RunDraft? {
        try await inner.load()
    }

    func save(_ draft: RunDraft) async throws {
        saveCount += 1
        if let gate = heldAt {
            heldAt = nil
            await gate.pass()
        }
        try await inner.save(draft)
    }

    func clear() async throws {
        try await inner.clear()
    }
}

/// The forgotten-run reminder, with the calls kept in order.
actor OrderedRunReminderScheduler: RunReminderScheduling {
    enum Call: Equatable {
        case schedule(Date)
        case cancel
    }

    private(set) var calls: [Call] = []

    var scheduled: [Date] {
        calls.compactMap { if case .schedule(let date) = $0 { date } else { nil } }
    }

    func scheduleForgotten(at date: Date) async {
        calls.append(.schedule(date))
    }

    func cancelForgotten() async {
        calls.append(.cancel)
    }
}

/// The ticks of the task that keeps the draft up to date without a point: the test gives them one by one.
final class RunTickSource: Sendable {
    private let continuations = Mutex<[AsyncStream<Void>.Continuation]>([])
    private let cadences = Mutex<[TimeInterval]>([])

    /// The cadence requested for each open stream, in order.
    var intervals: [TimeInterval] {
        cadences.withLock { $0 }
    }

    func stream(every interval: TimeInterval) -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        continuations.withLock { $0.append(continuation) }
        cadences.withLock { $0.append(interval) }
        return stream
    }

    /// One tick to the last open stream.
    func tick() {
        _ = continuations.withLock { $0.last }?.yield()
    }
}

/// The waits before each location restart: the test does not sleep, it notes the delay requested.
final class RunRestartLog: Sendable {
    private let recorded = Mutex<[TimeInterval]>([])

    var delays: [TimeInterval] {
        recorded.withLock { $0 }
    }

    func wait(_ delay: TimeInterval) {
        recorded.withLock { $0.append(delay) }
    }
}

/// The run service and its fakes, with a clock the test advances point by point.
struct RunSessionFixture {
    static let start = TestClock.date("2026-11-24T07:00")

    /// A text that keeps the whole event, to compare what was announced.
    static let spokenText: @Sendable (RunAnnouncementEvent) -> String = { event in
        switch event {
        case .kilometer(let kilometer, let moving, let split): "km \(kilometer) \(moving) \(split)"
        case .halfTarget: "mi-objectif"
        case .targetReached: "objectif atteint"
        case let .intervalBlock(block, repetitions, pace):
            "\(block.kind.rawValue) \(block.repetition)/\(repetitions)" + (pace.map { " allure \($0)" } ?? "")
        case .intervalsFinished(let pace): "fractionné terminé" + (pace.map { " allure \($0)" } ?? "")
        case .pace(.slowDown(let range)): "ralentis \(range.fastest)-\(range.slowest)"
        case .pace(.tooFast(let range)): "trop rapide \(range.fastest)-\(range.slowest)"
        case .pace(.tooSlow(let range)): "trop lent \(range.fastest)-\(range.slowest)"
        }
    }

    let clock = MutableClock(date: Self.start)
    let recorder: StubRunWorkoutRecorder
    let location: StubRunLocationTracker
    let announcer = StubRunAnnouncer()
    let activity = StubRunActivityController()
    let reminders = OrderedRunReminderScheduler()
    let drafts: CountingRunDraftStore
    let workouts: any WorkoutRepository
    let tracks = InMemoryRunTrackRepository()
    let profiles = InMemoryProfileRepository()
    let preferences = InMemoryRunPreferencesStore()
    let bestEfforts = InMemoryRunBestEffortStore()
    let ticks = RunTickSource()
    let restarts = RunRestartLog()
    let service: RunSessionService

    init(recorder: StubRunWorkoutRecorder = StubRunWorkoutRecorder(),
         location: StubRunLocationTracker = StubRunLocationTracker(), draft: RunDraft? = nil,
         workouts: any WorkoutRepository = InMemoryWorkoutRepository()) {
        self.recorder = recorder
        self.location = location
        self.workouts = workouts
        drafts = CountingRunDraftStore(draft)
        service = Self.makeService(recorder: recorder, location: location, announcer: announcer, activity: activity,
                                   reminders: reminders, drafts: drafts, workouts: workouts, tracks: tracks, profiles: profiles,
                                   preferences: preferences, bestEfforts: bestEfforts, ticks: ticks, clock: clock,
                                   restarts: restarts)
    }

    // swiftlint:disable:next function_parameter_count
    private static func makeService(recorder: StubRunWorkoutRecorder, location: StubRunLocationTracker, announcer: StubRunAnnouncer,
                                    activity: StubRunActivityController, reminders: OrderedRunReminderScheduler,
                                    drafts: CountingRunDraftStore, workouts: any WorkoutRepository,
                                    tracks: InMemoryRunTrackRepository, profiles: InMemoryProfileRepository,
                                    preferences: InMemoryRunPreferencesStore, bestEfforts: InMemoryRunBestEffortStore,
                                    ticks: RunTickSource, clock: MutableClock,
                                    restarts: RunRestartLog = RunRestartLog()) -> RunSessionService {
        RunSessionService(
            recorder: recorder, location: location, announcer: announcer, activity: activity, reminders: reminders,
            drafts: drafts, workouts: workouts, tracks: tracks, profiles: profiles, preferences: preferences,
            spokenText: Self.spokenText, now: { clock.now }, calendar: TestClock.calendar,
            keepAliveTicks: { ticks.stream(every: $0) }, restartDelay: { restarts.wait($0) }, bestEfforts: bestEfforts)
    }

    /// The service of a new app launch, on the same stores, after the process died: the HealthKit workout
    /// is not recovered.
    func relaunched(recorder: StubRunWorkoutRecorder = StubRunWorkoutRecorder(),
                    announcer: StubRunAnnouncer = StubRunAnnouncer()) -> RunSessionService {
        Self.makeService(recorder: recorder, location: StubRunLocationTracker(), announcer: announcer,
                         activity: StubRunActivityController(), reminders: OrderedRunReminderScheduler(), drafts: drafts,
                         workouts: workouts, tracks: tracks, profiles: profiles, preferences: preferences,
                         bestEfforts: bestEfforts, ticks: RunTickSource(), clock: clock)
    }

    var start: Date { Self.start }

    /// Delivers each point at the time of its timestamp and waits for the service to process it.
    func push(_ points: [RunTrackPoint]) async {
        let handled = await service.handledPointCount
        for (index, point) in points.enumerated() {
            clock.set(date: point.timestamp)
            await location.push(point)
            await service.waitUntilHandled(points: handled + index + 1)
        }
    }

    /// A state without a point (stationary, unavailable), awaited until it is processed.
    func push(event: RunLocationEvent) async {
        let handled = await service.handledPointCount
        await location.push(event: event)
        await service.waitUntilHandled(points: handled + 1)
    }

    /// The system closes the location stream; waits until the service has restarted tracking `starts` times in total.
    func endLocationStream(untilStarts starts: Int) async {
        await location.endStream()
        while await location.startCount < starts { await Task.yield() }
    }

    /// A heart rate delivered by the HealthKit workout, awaited until it is processed.
    func pushHeartRate(_ bpm: Double) async {
        let handled = await service.handledHeartRateCount
        await recorder.pushHeartRate(bpm)
        await service.waitUntilHandled(heartRates: handled + 1)
    }

    /// Advances the clock by `seconds`, gives a tick to the keep-alive task and waits for it to be processed.
    func tick(after seconds: TimeInterval) async {
        clock.set(date: clock.now.addingTimeInterval(seconds))
        let handled = await service.handledTickCount
        ticks.tick()
        await service.waitUntilHandled(ticks: handled + 1)
    }

    func advance(minutes: Double) {
        clock.set(date: clock.now.addingTimeInterval(minutes * 60))
    }

    /// A draft of `meters` at 3 m/s, interrupted at its last point.
    static func interruptedDraft(meters: Double) -> RunDraft {
        let points = RunTraceFactory.clean(meters: meters, speed: 3, start: start)
        return RunDraft(sessionID: UUID(), launch: .free(), startedAt: start, points: points,
                        updatedAt: points.last?.timestamp ?? start)
    }
}
