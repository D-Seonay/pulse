#if DEBUG
import Foundation
import Observation
import PulseWatchLink

/// Une Apple Watch simulée (spec V2c §8 point 5), pour essayer la séance en direct sans montre. Elle parle au pont comme le fait
/// WatchConnectivity : les commandes et les demandes sont des messages du codec passés à `reply(to:)`, la réponse est décodée
/// comme sur la montre, les comptes rendus passent par `receive(userInfo:)`. Elle traverse donc le décodage, le service de séance
/// (`applyFromWatch`, `watchRequestedState`), la passation Santé et la relecture de l'écran ouvert, comme une vraie montre ; seul
/// le transport est remplacé. L'état affiché est le dernier publié par le pont (`setDebugTap`), pas seulement la réponse à une
/// commande : un changement fait sur l'iPhone (repos, valeurs modifiées, fin de séance) arrive ici aussi.
@MainActor
@Observable
final class SimulatedWatch {
    /// Le dernier état publié ; `nil` : aucune séance.
    private(set) var state: WatchSessionState?
    private(set) var weightKg: Double?
    private(set) var reps: Int?
    private(set) var durationSeconds: Int?
    /// La séance HealthKit de la montre : en cours (depuis `workoutBeganAt`) ou aucune.
    private(set) var workoutRunning = false
    /// Ce que la montre affiche après la dernière action : « Non envoyé », « Montre injoignable », le compte rendu parti.
    private(set) var message: String?
    private(set) var pendingReports = 0
    /// Montre hors de portée : les commandes et les demandes sont refusées, les comptes rendus attendent (comme `transferUserInfo`).
    private(set) var isUnreachable = false

    @ObservationIgnored private let bridge: WatchConnectivityBridge
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var workoutBeganAt: Date?
    @ObservationIgnored private var lastSessionID: UUID?
    @ObservationIgnored private var queuedReports: [Data] = []

    init(bridge: WatchConnectivityBridge, now: @escaping @Sendable () -> Date = { Date.now }) {
        self.bridge = bridge
        self.now = now
    }

    var workout: WatchWorkoutStatus {
        workoutBeganAt.map { .running(beganAt: $0) } ?? .none
    }

    /// Valider est permis quand la série a toutes ses valeurs, même règle que la montre.
    var canValidate: Bool {
        guard let set = state?.current, state?.ending == nil else { return false }
        return WatchCrownStepper.canValidate(weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, in: set)
    }

    // MARK: - Branchement

    /// Écoute le pont, puis demande l'état comme l'app montre à son ouverture.
    func attach() async {
        bridge.setDebugTap { [weak self] message in
            Task { @MainActor in self?.receive(message) }
        }
        await requestState()
    }

    func detach() {
        bridge.setDebugTap(nil)
    }

    // MARK: - Ce que la montre reçoit

    private func receive(_ message: WatchMessage) {
        guard case let .state(received) = message else { return }
        apply(received)
    }

    /// Comme la montre : un état plus ancien que le sien est ignoré, « aucune séance » ne remplace pas une fin.
    private func apply(_ received: WatchSessionState?) {
        if let received, let current = state, received.revision < current.revision { return }
        if received == nil, state?.ending != nil { return }
        let previous = state?.current
        state = received
        if let received { lastSessionID = received.sessionID }
        if received?.current != previous { seedValues() }
    }

    /// Les valeurs de la couronne repartent de la série affichée.
    private func seedValues() {
        weightKg = state?.current?.weightKg
        reps = state?.current?.reps
        durationSeconds = state?.current?.durationSeconds
    }

    // MARK: - Couronne

    func stepCrown(_ field: WatchValueField, steps: Int) {
        guard let set = state?.current, let unit = state?.weightUnit else { return }
        switch field {
        case .weight: weightKg = WatchCrownStepper.step(.weight, from: weightKg, steps: steps, in: set, unit: unit)
        case .reps: reps = Int(WatchCrownStepper.step(.reps, from: reps.map(Double.init), steps: steps, in: set))
        case .duration:
            durationSeconds = Int(WatchCrownStepper.step(.duration, from: durationSeconds.map(Double.init), steps: steps, in: set))
        }
    }

    // MARK: - Ce que la montre envoie

    func requestState() async {
        await send(.requestState(workout: workout))
    }

    func validate() async {
        guard let set = state?.current else { return }
        await send(.command(.validate(setID: set.setID, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds),
                            workout: workout))
    }

    func adjustRest(by seconds: Int) async {
        guard let rest = state?.rest else { return }
        let command: WatchCommand = seconds < 0 ? .restMinus30(restStartedAt: rest.startedAt)
            : .restPlus30(restStartedAt: rest.startedAt)
        await send(.command(command, workout: workout))
    }

    func skipRest() async {
        guard let rest = state?.rest else { return }
        await send(.command(.skipRest(restStartedAt: rest.startedAt), workout: workout))
    }

    /// Un message avec réponse : refusé hors de portée, « Non envoyé » sur une réponse vide ou illisible.
    private func send(_ outgoing: WatchMessage) async {
        guard !isUnreachable else {
            message = String(localized: "Montre injoignable")
            return
        }
        guard let payload = try? WatchCodec.encode(outgoing) else { return }
        let reply = await bridge.reply(to: payload)
        guard let reply, case let .message(.state(replied)) = WatchCodec.decode(reply) else {
            message = WatchSessionText.notSent
            return
        }
        message = nil
        apply(replied)
    }

    // MARK: - Séance HealthKit et comptes rendus

    func setWorkoutRunning(_ running: Bool) {
        workoutRunning = running
        workoutBeganAt = running ? now() : nil
    }

    /// Le compte rendu de la séance Santé : « écrit » donne un entraînement à un identifiant neuf (Santé ne l'a pas, le rattrapage
    /// de la passation l'écrira plus tard), « jeté » dit à l'iPhone d'écrire le sien. Les FC sont d'exemple.
    func sendReport(saved: Bool) async {
        guard let sessionID = lastSessionID else {
            message = WatchSessionText.noSession
            return
        }
        let report = WatchWorkoutReport(sessionID: sessionID, outcome: saved ? .saved(workoutID: UUID()) : .discarded,
                                        averageHeartRate: saved ? 128 : nil, maxHeartRate: saved ? 162 : nil)
        guard let payload = try? WatchCodec.encode(.workoutReport(report)) else { return }
        if isUnreachable {
            queuedReports.append(payload)
            pendingReports = queuedReports.count
            message = String(localized: "Compte rendu en attente de la liaison")
            return
        }
        await bridge.receive(userInfo: payload)
        message = String(localized: "Compte rendu envoyé")
    }

    func setUnreachable(_ unreachable: Bool) async {
        isUnreachable = unreachable
        guard !unreachable else { return }
        let queued = queuedReports
        queuedReports = []
        pendingReports = 0
        for payload in queued { await bridge.receive(userInfo: payload) }
        if !queued.isEmpty { message = String(localized: "Comptes rendus en attente envoyés") }
        await requestState()
    }
}
#endif
