import Foundation
import PulseContent
import PulseDomain
import PulseServices
import PulseTestSupport
import Synchronization
import Testing

@testable import MixedSessionFeature

/// A clock the test moves on by hand.
final class MixedTestClock: Sendable {
    private let value: Mutex<Date>

    init(_ date: Date) {
        value = Mutex(date)
    }

    var now: Date { value.withLock { $0 } }

    func advance(seconds: TimeInterval) {
        value.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// A real `MixedSessionService` on the domain fakes and in-memory repositories, and the coordinator built on it.
@MainActor
struct MixedFeatureFixture {
    nonisolated static let start = Date(timeIntervalSince1970: 1_798_282_800)
    /// 2 rounds × (1 km run, SkiErg 1000 m, 100 wall balls at 6 kg): six steps.
    nonisolated static let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: "running", target: .meters(1000)),
        MixedStep(exerciseID: "ski-erg", target: .meters(1000)),
        MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6)
    ])
    nonisolated static let day = RoutineDay(order: 0, name: "Course + stations", kind: .strength, mixedCircuit: circuit)
    nonisolated static let launch = SessionLaunch.routine(day, programID: UUID(), recovery: nil, originalChosen: false,
                                                          profile: nil)

    let clock = MixedTestClock(Self.start)
    let workouts = InMemoryWorkoutRepository()
    let drafts: InMemoryMixedDraftStore
    let pendingRecaps = InMemoryMixedRecapPendingStore()
    let service: MixedSessionService
    let strengthActive: Bool

    /// `draft`: a session left by a previous process. `finishGate`: the HealthKit finish waits at this gate.
    init(draft: MixedDraft? = nil, strengthActive: Bool = false, finishGate: Gate? = nil) {
        drafts = InMemoryMixedDraftStore(draft)
        self.strengthActive = strengthActive
        let recorder = StubRunWorkoutRecorder()
        let recording: any RunWorkoutRecording = finishGate.map { GatedFinishRecorder(inner: recorder, gate: $0) } ?? recorder
        service = Self.makeService(recorder: recording, drafts: drafts, workouts: workouts, pendingRecaps: pendingRecaps,
                                   clock: clock)
    }

    private static func makeService(recorder: any RunWorkoutRecording, drafts: InMemoryMixedDraftStore,
                                    workouts: InMemoryWorkoutRepository, pendingRecaps: InMemoryMixedRecapPendingStore,
                                    clock: MixedTestClock) -> MixedSessionService {
        let content = ContentLibrary.bundled
        return MixedSessionService(
            recorder: recorder, announcer: StubRunAnnouncer(), activity: StubMixedActivityController(), drafts: drafts,
            workouts: workouts, preferences: InMemoryRunPreferencesStore(announcesKilometres: false),
            stepName: { content.exercise(id: $0)?.name.localized ?? $0 }, pendingRecaps: pendingRecaps, now: { clock.now },
            keepAliveTicks: { _ in AsyncStream { $0.finish() } })
    }

    func coordinator() -> MixedCoordinator {
        coordinator(on: service)
    }

    /// The coordinator of a new app launch: a new service on the same stores, after the process died.
    func relaunchedCoordinator() -> MixedCoordinator {
        coordinator(on: Self.makeService(recorder: StubRunWorkoutRecorder(), drafts: drafts, workouts: workouts,
                                         pendingRecaps: pendingRecaps, clock: clock))
    }

    private func coordinator(on service: MixedSessionService) -> MixedCoordinator {
        let strengthActive = strengthActive
        return MixedCoordinator(environment: MixedEnvironment(service: service, isStrengthSessionActive: { strengthActive }))
    }

    /// A coordinator on the start screen of `launch`, its last loads read.
    func preparedModel(_ coordinator: MixedCoordinator) async throws -> MixedModel {
        coordinator.prepare(Self.launch)
        let model = try #require(coordinator.model)
        await model.loadStart()
        return model
    }

    /// A completed session of the day, done an hour before the start, with wall balls (step 2) at `wallBallKg`.
    func seedPreviousSession(wallBallKg: Double) async throws {
        let date = Self.start.addingTimeInterval(-3_600)
        let sets = [
            WorkoutSet(order: 0, exercise: .content(id: "running"), exerciseName: "Course", setType: .working,
                       durationSeconds: 290, distanceMeters: 1000),
            WorkoutSet(order: 1, exercise: .content(id: "ski-erg"), exerciseName: "SkiErg", setType: .working,
                       durationSeconds: 250, distanceMeters: 1000),
            WorkoutSet(order: 2, exercise: .content(id: "wall-ball"), exerciseName: "Wall ball", setType: .working,
                       actualWeightKg: wallBallKg, actualReps: 100, durationSeconds: 300)
        ]
        let session = WorkoutSession(startedAt: date, endedAt: date.addingTimeInterval(900), kind: .strength, source: .pulse,
                                     status: .completed, routineDayID: Self.day.id, title: Self.day.name, sets: sets,
                                     createdAt: date, updatedAt: date)
        try await workouts.save(session)
    }

    /// A draft of the circuit started at `start`, two steps done, last written two minutes in.
    static func interruptedDraft() -> MixedDraft {
        MixedDraft(sessionID: UUID(), routineDayID: day.id, title: day.name, circuit: circuit, startedAt: start,
                   stepEnds: [50, 100], updatedAt: start.addingTimeInterval(120))
    }

    /// Moves the clock on by `seconds`, then taps « Étape suivante ».
    func advance(_ model: MixedModel, after seconds: TimeInterval) async {
        clock.advance(seconds: seconds)
        await model.advance()
    }
}
