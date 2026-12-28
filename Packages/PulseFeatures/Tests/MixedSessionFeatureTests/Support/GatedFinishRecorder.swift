import Foundation
import PulseDomain

/// A gate: `pass()` suspends the caller until `open()`, and the test can wait for a caller to arrive at it.
/// Copy of the one in `PulseServicesTests`: test targets do not share files.
actor Gate {
    private var isOpen = false
    private var arrivals = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var watchers: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        arrivals += 1
        let toWake = watchers
        watchers = []
        toWake.forEach { $0.resume() }
        guard !isOpen else { return }
        await withCheckedContinuation { held.append($0) }
    }

    func waitForArrival(_ count: Int = 1) async {
        while arrivals < count {
            await withCheckedContinuation { watchers.append($0) }
        }
    }

    func open() {
        isOpen = true
        let toWake = held
        held = []
        toWake.forEach { $0.resume() }
    }
}

/// A recorder whose `finish` waits at a gate, then finishes on the stub: a session suspended while it is being saved.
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
