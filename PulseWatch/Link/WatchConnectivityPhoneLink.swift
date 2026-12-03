import Foundation
import PulseWatchLink
import Synchronization
import WatchConnectivity

// Le lien de la montre avec l'iPhone (spec V2c §5.3), miroir exact du contrat écrit en tête de `WatchConnectivityBridge` :
//
// - chaque message est un dictionnaire `[WatchCodec.key: Data]`, jamais `sendMessageData` ;
// - l'état arrive par le contexte d'application et par `sendMessage` sans réponse ; la suppression d'un entraînement par
//   `transferUserInfo` ; tout passe au modèle par `receive(_:)` ;
// - les demandes d'état et les commandes partent par `sendMessage` avec réponse, une seule fois. La réponse est un `.state`, ou
//   vide quand l'iPhone ne lit pas sa séance : l'envoi lève alors (« Non envoyé » pour une commande, demande d'état ignorée),
//   jamais « aucune séance » ;
// - le compte rendu Santé part par `transferUserInfo`, en file.

/// `WatchPhoneLink` au-dessus de `WCSession`. Les rappels de `WCSession` arrivent sur une file d'arrière-plan : chacun passe au
/// modèle dans une tâche du fil principal. `WCSession` s'appelle depuis n'importe quel fil ; l'état mutable (activation, envois
/// en attente, modèle) est gardé par un `Mutex`, d'où `@unchecked Sendable` (`WCSession` n'est pas `Sendable`).
final class WatchConnectivityPhoneLink: NSObject, WCSessionDelegate, WatchPhoneLink, @unchecked Sendable {
    /// Aucune réponse dans le délai.
    struct ReplyTimeout: Error {}
    /// Réponse vide (séance illisible sur l'iPhone) ou sans état lisible.
    struct NoState: Error {}

    private struct State {
        var isActivated = false
        /// Ce qui attend l'activation de la session pour partir.
        var pending: [@Sendable () -> Void] = []
        weak var model: WatchSessionModel?
        /// Les messages passés au modèle et pas encore traités (une suppression HealthKit peut prendre un moment).
        var deliveriesInFlight = 0
        /// Appelé quand le dernier message en cours est traité : le délégué termine alors ses réveils en arrière-plan.
        var deliveriesSettled: (@MainActor @Sendable () -> Void)?
    }

    private let session: WCSession
    private let state = Mutex(State())

    init(session: WCSession = .default) {
        self.session = session
    }

    /// Branche le modèle qui reçoit les messages de l'iPhone, puis active la session. `settled` suit la fin du traitement du
    /// dernier message en cours.
    @MainActor
    func activate(delivering model: WatchSessionModel, settled: @escaping @MainActor @Sendable () -> Void) {
        state.withLock {
            $0.model = model
            $0.deliveriesSettled = settled
        }
        session.delegate = self
        session.activate()
    }

    var isReachable: Bool {
        session.isReachable
    }

    /// Vrai tant qu'un message reçu n'a pas fini d'être traité par le modèle : un réveil en arrière-plan attend sa fin.
    var hasDeliveriesInFlight: Bool {
        state.withLock { $0.deliveriesInFlight > 0 }
    }

    // MARK: - Vers l'iPhone

    func send(_ message: WatchMessage, timeout: Duration) async throws -> WatchMessage {
        let payload = try WatchCodec.encode(message)
        let reply = try await exchange(payload, timeout: timeout)
        switch WatchCodec.decode(reply) {
        case let .message(.state(state)):
            return .state(state)
        case let .unsupportedVersion(version):
            // L'iPhone répond dans une autre version : le modèle affiche « Mets Pulse à jour sur tes deux appareils ».
            await model?.receive(.unsupportedVersion(version))
            throw NoState()
        case .message, .unreadable:
            throw NoState()
        }
    }

    func transfer(_ report: WatchWorkoutReport) async {
        let payload: Data
        do {
            payload = try WatchCodec.encode(.workoutReport(report))
        } catch {
            return logger.failure("Compte rendu Santé non encodé", error)
        }
        whenActivated { [self] in _ = session.transferUserInfo([WatchCodec.key: payload]) }
    }

    /// Envoie et attend la réponse ; lève après `timeout`, que la session soit activée ou non. La continuation ne reprend qu'une
    /// fois : réponse, erreur de WatchConnectivity ou délai, le premier arrivé l'emporte.
    private func exchange(_ payload: Data, timeout: Duration) async throws -> Data? {
        let reply = PendingReply()
        return try await withCheckedThrowingContinuation { continuation in
            reply.wait(with: continuation)
            reply.setTimer(Task {
                do { try await Task.sleep(for: timeout) } catch { return }
                reply.resume(with: .failure(ReplyTimeout()))
            })
            whenActivated { [self] in
                // Délai passé avant l'activation : rien ne part, une commande en retard serait fausse (§5.3).
                guard reply.isPending else { return }
                session.sendMessage([WatchCodec.key: payload], replyHandler: { answer in
                    reply.resume(with: .success(answer[WatchCodec.key] as? Data))
                }, errorHandler: { error in
                    logger.failure("Message non envoyé à l'iPhone", error)
                    reply.resume(with: .failure(error))
                })
            }
        }
    }

    /// Lance `action` tout de suite si la session est activée, sinon à son activation.
    private func whenActivated(_ action: @escaping @Sendable () -> Void) {
        let isActivated = state.withLock { state in
            if !state.isActivated { state.pending.append(action) }
            return state.isActivated
        }
        if isActivated { action() }
    }

    // MARK: - Depuis l'iPhone

    private var model: WatchSessionModel? {
        state.withLock { $0.model }
    }

    /// Compté avant de rendre la main à `WCSession` : quand elle n'a plus rien à livrer, le message est déjà compté en cours,
    /// et le réveil en arrière-plan attend que le modèle l'ait traité (suppression HealthKit comprise).
    private func deliver(_ payload: Any?) {
        let decoded = WatchCodec.decode(payload as? Data)
        state.withLock { $0.deliveriesInFlight += 1 }
        Task { @MainActor [weak self] in
            await self?.model?.receive(decoded)
            self?.deliveryFinished()
        }
    }

    @MainActor
    private func deliveryFinished() {
        let settled = state.withLock { state -> (@MainActor @Sendable () -> Void)? in
            state.deliveriesInFlight -= 1
            return state.deliveriesInFlight == 0 ? state.deliveriesSettled : nil
        }
        settled?()
    }

    /// La joignabilité est relue au moment de la passer au modèle : deux changements rapprochés finissent sur la bonne valeur.
    private func deliverReachability() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await model?.reachabilityChanged(session.isReachable)
        }
    }

    // MARK: WCSessionDelegate

    /// À l'activation, les envois en attente partent, puis le modèle reçoit le dernier contexte (arrivé peut-être app fermée) et
    /// la joignabilité.
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        if let error { logger.failure("Session WatchConnectivity non activée", error) }
        guard activationState == .activated else { return }
        let pending = state.withLock { state in
            state.isActivated = true
            defer { state.pending = [] }
            return state.pending
        }
        pending.forEach { $0() }
        if let context = session.receivedApplicationContext[WatchCodec.key] { deliver(context) }
        deliverReachability()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        deliverReachability()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        deliver(applicationContext[WatchCodec.key])
    }

    /// L'état envoyé sans attendre de réponse, quand la montre est joignable.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        deliver(message[WatchCodec.key])
    }

    /// La suppression d'un entraînement écrit par la montre, livrée en file même app suspendue ; le modèle la garde jusqu'à ce
    /// que HealthKit l'ait faite.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        deliver(userInfo[WatchCodec.key])
    }

    func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: (any Error)?) {
        if let error { logger.failure("Compte rendu Santé non transmis à l'iPhone", error) }
    }
}

/// La réponse attendue d'un envoi : la continuation reprend une seule fois, le verrou y veille, et le minuteur du délai
/// s'arrête avec elle.
private final class PendingReply: Sendable {
    private struct Waiting {
        var continuation: CheckedContinuation<Data?, any Error>?
        var timer: Task<Void, Never>?
    }

    private let waiting = Mutex(Waiting())

    var isPending: Bool {
        waiting.withLock { $0.continuation != nil }
    }

    func wait(with continuation: CheckedContinuation<Data?, any Error>) {
        waiting.withLock { $0.continuation = continuation }
    }

    /// Le minuteur du délai ; arrêté tout de suite si la réponse est déjà arrivée.
    func setTimer(_ timer: Task<Void, Never>) {
        let isPending = waiting.withLock { waiting in
            if waiting.continuation != nil { waiting.timer = timer }
            return waiting.continuation != nil
        }
        if !isPending { timer.cancel() }
    }

    func resume(with result: Result<Data?, any Error>) {
        let taken = waiting.withLock { waiting in
            defer { waiting = Waiting() }
            return waiting
        }
        taken.timer?.cancel()
        taken.continuation?.resume(with: result)
    }
}
