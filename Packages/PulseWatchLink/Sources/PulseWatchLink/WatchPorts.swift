import Foundation

// Les ports de la montre (spec V2c §7) : la cible PulseWatch y branche WatchConnectivity, HealthKit, les vibrations et VoiceOver.
// `WatchSessionModel` ne connaît qu'eux, ce qui le rend testable sans montre (§8). Les doublures servent aux tests et aux aperçus.

/// Autorisation Santé de la montre (écriture des entraînements).
public enum WatchHealthAuthorization: Sendable, Equatable {
    case notDetermined, authorized, denied
}

// Ce que rend la fin d'un entraînement écrit : son identifiant dans Santé et la FC moyenne et maximale, pour le récap.
// swiftlint:disable:next large_tuple
public typealias WatchWorkoutSummary = (workoutID: UUID, average: Double?, max: Double?)

/// Le lien avec l'iPhone (WatchConnectivity).
public protocol WatchPhoneLink: Sendable {
    var isReachable: Bool { get async }
    /// Envoie et attend la réponse ; lève après `timeout`.
    func send(_ message: WatchMessage, timeout: Duration) async throws -> WatchMessage
    /// File garantie (transferUserInfo).
    func transfer(_ report: WatchWorkoutReport) async
}

/// La séance HealthKit de la montre.
public protocol WatchWorkoutRunning: Sendable {
    func authorization() async -> WatchHealthAuthorization
    func requestAuthorization() async -> WatchHealthAuthorization
    func begin(at date: Date) async throws
    var status: WatchWorkoutStatus { get async }
    func heartRates() async -> AsyncStream<Double>
    /// Termine et écrit avec la métadonnée HKMetadataKeyExternalUUID ; rend l'identifiant et le résumé FC.
    func finish(sessionID: UUID, endedAt: Date) async throws -> WatchWorkoutSummary
    func discard() async
    /// Reprise après un plantage ; vrai si une séance a été retrouvée.
    func recover() async -> Bool
    /// Supprime un entraînement écrit par la montre : l'iPhone ne peut pas supprimer ce qu'elle a écrit (spec §12, vérification a).
    /// Vrai quand c'est fait ou qu'il n'y a rien à faire ; faux quand HealthKit a refusé (montre verrouillée) : la demande est
    /// gardée et retentée.
    func deleteWorkout(id: UUID) async -> Bool
}

public protocol WatchHaptics: Sendable {
    func restEnded() async
    func validated() async
}

public protocol WatchAnnouncing: Sendable {
    func announce(_ text: String) async
}

// MARK: - Doublures

/// Lien simulé : enregistre les messages et répond par `reply` (nil : pas de réponse, l'envoi lève comme après le délai).
public actor StubWatchPhoneLink: WatchPhoneLink {
    public struct NoReply: Error {}

    public var isReachable: Bool
    public private(set) var sent: [WatchMessage] = []
    public private(set) var timeouts: [Duration] = []
    public private(set) var transfers: [WatchWorkoutReport] = []
    private var reply: @Sendable (WatchMessage) -> WatchMessage?

    public init(isReachable: Bool = true, reply: @escaping @Sendable (WatchMessage) -> WatchMessage? = { _ in nil }) {
        self.isReachable = isReachable
        self.reply = reply
    }

    public func setReachable(_ reachable: Bool) { isReachable = reachable }
    public func setReply(_ reply: @escaping @Sendable (WatchMessage) -> WatchMessage?) { self.reply = reply }

    public func send(_ message: WatchMessage, timeout: Duration) async throws -> WatchMessage {
        sent.append(message)
        timeouts.append(timeout)
        guard let answer = reply(message) else { throw NoReply() }
        return answer
    }

    public func transfer(_ report: WatchWorkoutReport) async { transfers.append(report) }
}

/// Séance HealthKit simulée : enregistre les appels, `begin` la passe en cours, `finish` et `discard` l'arrêtent.
public actor StubWatchWorkout: WatchWorkoutRunning {
    public struct BeginFailed: Error {}
    /// Un appel que le test peut retenir : il reste suspendu jusqu'à `release`, l'acteur traite les autres appels entre-temps.
    public enum Call: Sendable, Hashable { case finish, discard }

    public private(set) var status: WatchWorkoutStatus = .none
    public private(set) var begins: [Date] = []
    public private(set) var finishes: [(sessionID: UUID, endedAt: Date)] = []
    public private(set) var discards = 0
    public private(set) var deletedWorkouts: [UUID] = []
    private var deleteFails = false
    private var currentAuthorization: WatchHealthAuthorization
    private let requestedAuthorization: WatchHealthAuthorization
    private let heartRateValues: [Double]
    private var heartRateContinuation: AsyncStream<Double>.Continuation?
    private let summary: WatchWorkoutSummary
    private let recovered: Bool
    private let beginFails: Bool
    private var held: Set<Call> = []
    private var suspended: [Call: CheckedContinuation<Void, Never>] = [:]
    private var suspensionWaiters: [Call: [CheckedContinuation<Void, Never>]] = [:]

    public init(
        authorization: WatchHealthAuthorization = .authorized, requestedAuthorization: WatchHealthAuthorization = .authorized,
        heartRates: [Double] = [], summary: WatchWorkoutSummary = (UUID(), nil, nil),
        recovered: WatchWorkoutStatus? = nil, beginFails: Bool = false
    ) {
        currentAuthorization = authorization
        self.requestedAuthorization = requestedAuthorization
        heartRateValues = heartRates
        self.summary = summary
        self.recovered = recovered != nil
        status = recovered ?? .none
        self.beginFails = beginFails
    }

    public func authorization() async -> WatchHealthAuthorization { currentAuthorization }

    public func requestAuthorization() async -> WatchHealthAuthorization {
        currentAuthorization = requestedAuthorization
        return currentAuthorization
    }

    public func begin(at date: Date) async throws {
        begins.append(date)
        if beginFails { throw BeginFailed() }
        status = .running(beganAt: date)
    }

    /// Les valeurs données à l'initialisation, puis le flux reste ouvert, comme pendant une vraie séance, jusqu'à
    /// `endBySystem()`.
    public func heartRates() async -> AsyncStream<Double> {
        let (stream, continuation) = AsyncStream.makeStream(of: Double.self)
        heartRateValues.forEach { continuation.yield($0) }
        heartRateContinuation = continuation
        return stream
    }

    /// La séance HealthKit arrêtée par le système (une autre app d'entraînement) : elle ne tourne plus et le flux de FC se
    /// termine.
    public func endBySystem() {
        status = .none
        heartRateContinuation?.finish()
        heartRateContinuation = nil
    }

    public func finish(sessionID: UUID, endedAt: Date) async throws -> WatchWorkoutSummary {
        await gate(.finish)
        finishes.append((sessionID, endedAt))
        status = .none
        return summary
    }

    public func discard() async {
        await gate(.discard)
        discards += 1
        status = .none
    }

    public func recover() async -> Bool { recovered }

    /// Fait échouer les suppressions qui suivent (montre verrouillée), ou les laisse passer.
    public func setDeleteFails(_ fails: Bool) { deleteFails = fails }

    public func deleteWorkout(id: UUID) async -> Bool {
        guard !deleteFails else { return false }
        deletedWorkouts.append(id)
        return true
    }

    // MARK: Appels retenus

    /// Le prochain appel `call` restera suspendu jusqu'à `release(call)`.
    public func hold(_ call: Call) { held.insert(call) }

    /// Attend que l'appel retenu soit suspendu (ou que la tâche soit annulée).
    public func waitUntilSuspended(_ call: Call) async {
        guard suspended[call] == nil else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { suspensionWaiters[call, default: []].append($0) }
        } onCancel: {
            Task { await self.stopWaiting(for: call) }
        }
    }

    private func stopWaiting(for call: Call) {
        suspensionWaiters.removeValue(forKey: call)?.forEach { $0.resume() }
    }

    public func release(_ call: Call) {
        held.remove(call)
        suspended.removeValue(forKey: call)?.resume()
    }

    private func gate(_ call: Call) async {
        guard held.remove(call) != nil else { return }
        await withCheckedContinuation { continuation in
            suspended[call] = continuation
            suspensionWaiters.removeValue(forKey: call)?.forEach { $0.resume() }
        }
    }
}

public actor StubWatchHaptics: WatchHaptics {
    public enum Event: Sendable, Equatable { case restEnded, validated }

    public private(set) var events: [Event] = []

    public init() {}

    public func restEnded() async { events.append(.restEnded) }
    public func validated() async { events.append(.validated) }
}

public actor StubWatchAnnouncer: WatchAnnouncing {
    public private(set) var announcements: [String] = []

    public init() {}

    public func announce(_ text: String) async { announcements.append(text) }
}
