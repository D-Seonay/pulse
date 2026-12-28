import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseTestSupport

@testable import PulseServices

/// The mixed-day service and its fakes, with a clock the test advances by hand.
struct MixedSessionFixture {
    static let start = TestClock.date("2026-12-26T09:00")
    static let names = ["running": "Course", "skierg": "SkiErg", "wall-balls": "Wall balls"]
    static let stepName: @Sendable (String) -> String = { names[$0] ?? $0 }
    /// 2 rounds × (1 km run, SkiErg 1000 m, 100 wall balls at 6 kg): six steps.
    static let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: "running", target: .meters(1000)),
        MixedStep(exerciseID: "skierg", target: .meters(1000)),
        MixedStep(exerciseID: "wall-balls", target: .reps(100), loadKg: 6)
    ])
    static let programID = UUID()
    static let day = RoutineDay(order: 0, name: "Course + stations", kind: .strength, mixedCircuit: circuit)
    static let launch = SessionLaunch(title: day.name, day: day, programID: programID,
                                      policy: ProgressionPolicy(allowsIncrease: false))

    let clock = MutableClock(date: Self.start)
    let recorder: StubRunWorkoutRecorder
    let announcer = StubRunAnnouncer()
    let activity = StubMixedActivityController()
    let drafts: InMemoryMixedDraftStore
    let workouts: InMemoryWorkoutRepository
    let preferences: InMemoryRunPreferencesStore
    let analytics = RecordingAnalytics()
    let pendingRecaps = InMemoryMixedRecapPendingStore()
    let ticks = RunTickSource()
    let service: MixedSessionService

    /// `finishGate`: the HealthKit finish waits at this gate before finishing.
    init(recorder: StubRunWorkoutRecorder = StubRunWorkoutRecorder(), draft: MixedDraft? = nil, announces: Bool = true,
         workouts: InMemoryWorkoutRepository = InMemoryWorkoutRepository(), finishGate: Gate? = nil) {
        self.recorder = recorder
        self.workouts = workouts
        drafts = InMemoryMixedDraftStore(draft)
        preferences = InMemoryRunPreferencesStore(announcesKilometres: announces)
        let recording: any RunWorkoutRecording = finishGate.map { GatedFinishRecorder(inner: recorder, gate: $0) } ?? recorder
        service = Self.makeService(recorder: recording, announcer: announcer, activity: activity, drafts: drafts,
                                   workouts: workouts, preferences: preferences, analytics: analytics,
                                   pendingRecaps: pendingRecaps, clock: clock, ticks: ticks)
    }

    // swiftlint:disable:next function_parameter_count
    private static func makeService(recorder: any RunWorkoutRecording, announcer: StubRunAnnouncer,
                                    activity: StubMixedActivityController, drafts: InMemoryMixedDraftStore,
                                    workouts: InMemoryWorkoutRepository, preferences: InMemoryRunPreferencesStore,
                                    analytics: RecordingAnalytics, pendingRecaps: InMemoryMixedRecapPendingStore, clock: MutableClock,
                                    ticks: RunTickSource) -> MixedSessionService {
        MixedSessionService(
            recorder: recorder, announcer: announcer, activity: activity, drafts: drafts, workouts: workouts,
            preferences: preferences, stepName: Self.stepName, analytics: analytics, pendingRecaps: pendingRecaps, now: { clock.now },
            keepAliveTicks: { ticks.stream(every: $0) })
    }

    /// The service of a new app launch on the same stores, after the process died.
    func relaunched(recorder: StubRunWorkoutRecorder, activity: StubMixedActivityController = StubMixedActivityController())
        -> MixedSessionService {
        Self.makeService(recorder: recorder, announcer: StubRunAnnouncer(), activity: activity, drafts: drafts,
                         workouts: workouts, preferences: preferences, analytics: RecordingAnalytics(),
                         pendingRecaps: pendingRecaps, clock: clock, ticks: RunTickSource())
    }

    var start: Date { Self.start }

    func startSession() async throws {
        try await service.start(Self.launch, circuit: Self.circuit)
    }

    /// Moves the clock on by `seconds`, then taps « Étape suivante ».
    func advance(after seconds: TimeInterval) async {
        clock.set(date: clock.now.addingTimeInterval(seconds))
        await service.advance()
    }

    /// Moves the clock on by `seconds`, gives a tick to the keep-alive task and waits for it to be handled.
    func tick(after seconds: TimeInterval) async {
        clock.set(date: clock.now.addingTimeInterval(seconds))
        let handled = await service.handledTickCount
        ticks.tick()
        await service.waitUntilHandled(ticks: handled + 1)
    }

    /// A draft of this circuit started at `start` with these step ends, last written at `updatedAt`.
    static func draft(stepEnds: [Double], pauses: [RunPause] = [], updatedAt: Date) -> MixedDraft {
        MixedDraft(sessionID: UUID(), programID: programID, routineDayID: day.id, title: day.name, circuit: circuit,
                   startedAt: start, pauses: pauses, stepEnds: stepEnds, updatedAt: updatedAt)
    }
}

/// A recorder whose `finish` waits at a gate, then finishes on the stub: a finish suspended on HealthKit.
actor GatedFinishRecorder: RunWorkoutRecording {
    let inner: StubRunWorkoutRecorder
    let gate: Gate

    init(inner: StubRunWorkoutRecorder, gate: Gate) {
        self.inner = inner
        self.gate = gate
    }

    func writeAccess() async -> HealthWriteAccess { await inner.writeAccess() }
    func requestWriteAccess() async -> HealthWriteAccess { await inner.requestWriteAccess() }
    func start(sessionID: UUID, at date: Date) async throws -> AsyncStream<Double> {
        try await inner.start(sessionID: sessionID, at: date)
    }
    func pause(at date: Date) async { await inner.pause(at: date) }
    func resume(at date: Date) async { await inner.resume(at: date) }
    func finish(_ entry: RunWorkoutEntry) async throws -> UUID? {
        await gate.pass()
        return try await inner.finish(entry)
    }
    func save(_ entry: RunWorkoutEntry) async throws -> UUID { try await inner.save(entry) }
    func deleteWorkout(id: UUID) async throws { try await inner.deleteWorkout(id: id) }
    func deleteWorkout(forRun sessionID: UUID) async throws { try await inner.deleteWorkout(forRun: sessionID) }
    func discard() async { await inner.discard() }
    func recoverActiveSession() async -> Bool { await inner.recoverActiveSession() }
}
