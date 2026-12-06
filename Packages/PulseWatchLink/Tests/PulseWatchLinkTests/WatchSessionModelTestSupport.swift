import Foundation
import Observation
@testable import PulseWatchLink

// Horloge réglable, données et banc des tests de `WatchSessionModel`.

// MARK: - Horloge réglable

/// Horloge de test : `sleep` suspend jusqu'à ce que le test avance l'heure au-delà de l'échéance. `waitForSleeper` attend qu'une
/// tâche dorme jusqu'à une échéance donnée, sans attente réelle ni boucle de `Task.yield`.
final class TestClock: @unchecked Sendable {
    private struct Sleeper {
        let deadline: Date
        let continuation: CheckedContinuation<Void, Error>
    }

    private let lock = NSLock()
    private var current: Date
    private var sleepers: [UUID: Sleeper] = [:]
    private var cancelled: Set<UUID> = []
    private var watchers: [(deadline: Date, gate: Gate)] = []

    init(_ start: Date) { current = start }

    var now: Date { lock.withLock { current } }
    /// Les échéances des tâches qui dorment, triées.
    var deadlines: [Date] { lock.withLock { sleepers.values.map(\.deadline).sorted() } }

    func sleep(_ duration: Duration) async throws {
        let id = UUID()
        let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                enum Outcome { case cancelled, now, wait([Gate]) }
                let outcome: Outcome = lock.withLock {
                    if cancelled.remove(id) != nil { return .cancelled }
                    let deadline = current.addingTimeInterval(seconds)
                    guard deadline > current else { return .now }
                    sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    let woken = watchers.filter { Self.same($0.deadline, deadline) }.map(\.gate)
                    watchers.removeAll { Self.same($0.deadline, deadline) }
                    return .wait(woken)
                }
                switch outcome {
                case .cancelled: continuation.resume(throwing: CancellationError())
                case .now: continuation.resume()
                case let .wait(woken): woken.forEach { $0.open() }
                }
            }
        } onCancel: {
            let sleeper: Sleeper? = lock.withLock {
                if let sleeper = sleepers.removeValue(forKey: id) { return sleeper }
                cancelled.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Avance l'heure et réveille les tâches dont l'échéance est passée.
    func advance(to date: Date) {
        let due: [Sleeper] = lock.withLock {
            current = date
            let due = sleepers.filter { $0.value.deadline <= date.addingTimeInterval(0.001) }
            due.keys.forEach { sleepers.removeValue(forKey: $0) }
            return Array(due.values)
        }
        due.forEach { $0.continuation.resume() }
    }

    func set(_ date: Date) { lock.withLock { current = date } }

    /// Attend qu'une tâche dorme jusqu'à `deadline` (ou que le test soit annulé par sa limite de temps).
    func waitForSleeper(until deadline: Date) async {
        let gate = Gate()
        let present = lock.withLock {
            if sleepers.values.contains(where: { Self.same($0.deadline, deadline) }) { return true }
            watchers.append((deadline, gate))
            return false
        }
        if present { gate.open() }
        await gate.wait()
    }

    private static func same(_ lhs: Date, _ rhs: Date) -> Bool { abs(lhs.timeIntervalSince(rhs)) < 0.001 }
}

/// Porte à ouverture unique : `wait` rend la main dès qu'elle est ouverte, ou quand la tâche est annulée (limite de temps du test),
/// pour qu'un test raté échoue au lieu de rester bloqué.
final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var continuation: CheckedContinuation<Void, Never>?

    func open() {
        let waiting: CheckedContinuation<Void, Never>? = lock.withLock {
            isOpen = true
            defer { continuation = nil }
            return continuation
        }
        waiting?.resume()
    }

    func wait() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeNow = lock.withLock {
                    if isOpen { return true }
                    self.continuation = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        } onCancel: {
            open()
        }
    }
}

// MARK: - Données

let start = Date(timeIntervalSince1970: 1_800_000_000)
let sessionA = UUID()
let sessionB = UUID()
let setOne = UUID()
let setTwo = UUID()

func makeSet(
    _ id: UUID = setOne, number: Int = 1, load: WatchLoadKind = .external, weightKg: Double? = 70, reps: Int? = 5,
    lastWeightKg: Double? = nil
) -> WatchSet {
    WatchSet(
        setID: id, exerciseName: "Développé couché", number: number, count: 4, kind: .working, load: load, tracksDuration: false,
        weightKg: weightKg, reps: reps, durationSeconds: nil, isEdited: false, incrementKg: 2.5,
        lastWeightKg: lastWeightKg, lastReps: nil, lastDurationSeconds: nil
    )
}

func makeState(
    _ session: UUID = sessionA, revision: TimeInterval = 10, title: String = "Push", current: WatchSet? = makeSet(),
    rest: WatchRest? = nil, lastAction: TimeInterval = 0, unit: WatchWeightUnit = .kg, ending: WatchSessionEnding? = nil
) -> WatchSessionState {
    WatchSessionState(
        sessionID: session, revision: start.addingTimeInterval(revision), title: title, startedAt: start,
        lastActionAt: start.addingTimeInterval(lastAction), current: current, rest: rest, doneSets: 0, plannedSets: 4,
        weightUnit: unit, ending: ending
    )
}

func makeRest(endsIn seconds: TimeInterval, startedAt: TimeInterval = 0) -> WatchRest {
    WatchRest(
        startedAt: start.addingTimeInterval(startedAt), endsAt: start.addingTimeInterval(seconds), nextSet: "Développé couché, série 2"
    )
}

func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

func message(_ state: WatchSessionState?) -> WatchCodec.Decoded { .message(.state(state)) }

// MARK: - Banc

@MainActor
struct Bench {
    let clock: TestClock
    let link: StubWatchPhoneLink
    let workout: StubWatchWorkout
    let haptics = StubWatchHaptics()
    let announcer = StubWatchAnnouncer()
    let model: WatchSessionModel

    init(
        clock: TestClock = TestClock(start), reachable: Bool = true, workout: StubWatchWorkout = StubWatchWorkout(),
        deletions: InMemoryWatchDeletionStore = InMemoryWatchDeletionStore()
    ) async {
        self.clock = clock
        link = StubWatchPhoneLink(isReachable: reachable)
        self.workout = workout
        model = WatchSessionModel(
            link: link, workout: workout, haptics: haptics, announcer: announcer, deletions: deletions, now: { clock.now },
            sleep: { try await clock.sleep($0) }
        )
        await model.launched()
    }

    /// Attend, au fil des changements observés du modèle, que la condition soit vraie.
    func until(_ condition: @escaping @MainActor (WatchSessionModel) -> Bool) async {
        while !condition(model), !Task.isCancelled {
            let gate = Gate()
            withObservationTracking { _ = condition(model) } onChange: { gate.open() }
            await gate.wait()
        }
    }

    /// Attend la fin d'une tâche lancée par le test, ou l'annulation du test par sa limite de temps : une régression qui bloque
    /// la tâche fait échouer le test au lieu de figer la suite.
    func settle(_ task: Task<Void, Never>) async {
        let gate = Gate()
        Task {
            await task.value
            gate.open()
        }
        await gate.wait()
    }

    func commands() async -> [WatchCommand] {
        await link.sent.compactMap { if case let .command(command, _) = $0 { command } else { nil } }
    }
}
