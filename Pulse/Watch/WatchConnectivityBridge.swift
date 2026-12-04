import Foundation
import LiveSessionFeature
import PulseDomain
import PulseServices
import PulseWatchLink
import Synchronization
import WatchConnectivity

// Le pont WatchConnectivity de l'iPhone (spec V2c §5.3). Le contrat du fil, que l'app montre suit à l'identique :
//
// - Chaque message est un dictionnaire `[WatchCodec.key: Data]`, la donnée étant `WatchCodec.encode(_:)` : jamais
//   `sendMessageData`, jamais d'autre clé.
// - iPhone vers montre, l'état (`.state`) : `updateApplicationContext` à chaque état (le dernier l'emporte, livré même app montre
//   fermée), plus `sendMessage` sans réponse quand la montre est joignable, pour un affichage immédiat. À la fin d'une séance,
//   l'état final (qui porte la fin) est le dernier envoyé : « aucune séance » ne le suit pas, il l'écraserait dans le contexte
//   avant que la montre ne l'ait lu, et la montre l'ignore de toute façon après une fin. « Aucune séance » ne part seul que sans
//   état final (snapshot illisible, effacement).
// - iPhone vers montre, la suppression d'un entraînement écrit par la montre (`.deleteWorkout`) : `transferUserInfo`, en file.
// - Montre vers iPhone, les demandes d'état et les commandes : `sendMessage` avec réponse, envoyée une seule fois. C'est un
//   `.state` : l'état à jour après la commande, l'état courant après une demande. Un message illisible, d'une version inconnue
//   ou qui n'attend pas de réponse reçoit l'état courant, sans rien appliquer : la montre n'attend pas son délai pour rien, et
//   une montre d'une version plus récente voit la version de l'iPhone dans la réponse (« Mets Pulse à jour sur tes deux
//   appareils »). La réponse est vide (`[:]`) quand le snapshot ne se lit pas (iPhone pas encore déverrouillé) : « aucune
//   séance » ferait jeter à la montre sa séance HealthKit. L'app montre lève sur une réponse vide : « Non envoyé » pour une
//   commande, demande d'état ignorée. De même avant le branchement du service (impossible une fois l'app lancée).
// - Montre vers iPhone, le compte rendu Santé (`.workoutReport`) : `transferUserInfo`, reçu par `didReceiveUserInfo`.
//
// Sans montre jumelée, sans app montre installée ou avant l'activation de la session, rien ne part et l'app montre ne s'ouvre pas.
// Une fois la session activée (ou la montre changée, l'app montre installée), l'état d'une séance en cours part : une séance
// démarrée juste avant l'activation (intention au lancement à froid) rejoint ainsi la montre, sans ouvrir l'app montre après coup.

/// Ce que le pont lit de la session WatchConnectivity.
struct WatchLinkStatus: Sendable, Equatable {
    var isActivated: Bool
    var isPaired: Bool
    var isWatchAppInstalled: Bool
    var isReachable: Bool

    /// Session activée, montre jumelée et app montre installée : la seule situation où le pont envoie.
    var hasWatchApp: Bool {
        isActivated && isPaired && isWatchAppInstalled
    }

    /// iPad, tests, aperçus : pas de montre.
    static let unavailable = WatchLinkStatus(isActivated: false, isPaired: false, isWatchAppInstalled: false, isReachable: false)
}

/// La session WatchConnectivity vue par le pont : un petit protocole au-dessus de `WCSession`, pour le tester sans montre. Les
/// charges sont les données du codec ; l'adaptateur les met sous `WatchCodec.key`.
protocol WatchTransport: Sendable {
    var status: WatchLinkStatus { get }
    /// Branche le destinataire des messages de la montre, puis active la session.
    func activate(receiver: any WatchMessageReceiving)
    func updateApplicationContext(_ payload: Data) throws
    /// Sans réponse attendue ; un échec est noté au journal.
    func sendMessage(_ payload: Data)
    func transferUserInfo(_ payload: Data)
}

/// Le destinataire des messages de la montre.
protocol WatchMessageReceiving: Sendable {
    /// La réponse à un message reçu par `sendMessage`, ou `nil` pour une réponse vide.
    func reply(to payload: Data?) async -> Data?
    /// Un message reçu par `transferUserInfo`.
    func receive(userInfo payload: Data?) async
    /// Session activée, montre jumelée ou app montre installée ou retirée.
    func watchLinkChanged() async
}

/// La montre, seconde vue de la séance en direct (spec V2c §5.1) : publie l'état que lui passe `ActiveSessionService`, ouvre
/// l'app montre au début d'une séance, envoie les suppressions d'entraînements, et ramène au service les commandes et les
/// demandes de la montre. Le service est branché après sa construction (`connect`), puisqu'il reçoit le pont.
final class WatchConnectivityBridge: SessionWatchPublishing, WatchWorkoutDeletionForwarding, WatchWorkoutErasing,
    WatchMessageReceiving, Sendable {
    /// Ce qui reçoit les messages de la montre.
    private struct Inbox: Sendable {
        var service: ActiveSessionService
        var handoff: WatchHealthHandoff?
        var heartRates: RecapHeartRates
    }

    private let transport: any WatchTransport
    private let launcher: any WatchAppLaunching
    private let preferences: any WatchPreferencesStore
    private let inbox = Mutex<Inbox?>(nil)
    /// Après une commande ou un compte rendu de la montre : l'écran ouvert relit la séance, comme après un bouton de la Live
    /// Activity.
    private let sessionChanged = Mutex<(@Sendable () async -> Void)?>(nil)
    /// Les Réglages ouverts, qui suivent le jumelage et l'installation de l'app montre.
    private let linkObservers = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])
    #if DEBUG
    /// La montre simulée de l'écran de debug : elle reçoit chaque message publié, même sans montre jumelée.
    private let debugTap = Mutex<(@Sendable (WatchMessage) -> Void)?>(nil)
    #endif

    init(transport: any WatchTransport, launcher: any WatchAppLaunching, preferences: any WatchPreferencesStore) {
        self.transport = transport
        self.launcher = launcher
        self.preferences = preferences
    }

    var status: WatchLinkStatus {
        transport.status
    }

    /// Branche le seul service de séance, la passation Santé (`nil` sans Apple Santé) et la FC du récap.
    func connect(service: ActiveSessionService, handoff: WatchHealthHandoff?, heartRates: RecapHeartRates) {
        inbox.withLock { $0 = Inbox(service: service, handoff: handoff, heartRates: heartRates) }
    }

    /// Un événement à chaque changement de jumelage ou d'installation (`watchLinkChanged`), tant que le flux est suivi.
    func linkChanges() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let token = UUID()
            linkObservers.withLock { $0[token] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.linkObservers.withLock { _ = $0.removeValue(forKey: token) }
            }
        }
    }

    #if DEBUG
    /// Branche (ou débranche, avec `nil`) la montre simulée : seul le dernier branchement reçoit les messages.
    func setDebugTap(_ tap: (@Sendable (WatchMessage) -> Void)?) {
        debugTap.withLock { $0 = tap }
    }
    #endif

    func onSessionChange(_ handler: @escaping @Sendable () async -> Void) {
        sessionChanged.withLock { $0 = handler }
    }

    // MARK: - Vers la montre

    /// Appelé dans la file du service : l'ouverture de l'app montre part sans attendre sa réponse. Une séance passée n'arrive
    /// jamais ici.
    func start(_ state: WatchSessionState) async {
        if transport.status.hasWatchApp, preferences.opensWatchAppOnStart { launcher.launchWatchApp() }
        publish(.state(state))
    }

    func update(_ state: WatchSessionState) async {
        publish(.state(state))
    }

    func end(_ finalState: WatchSessionState?) async {
        publish(.state(finalState))
    }

    func forwardDeletion(workoutID: UUID) async {
        guard transport.status.hasWatchApp, let payload = Self.encoded(.deleteWorkout(workoutID)) else { return }
        transport.transferUserInfo(payload)
    }

    private func publish(_ message: WatchMessage) {
        #if DEBUG
        debugTap.withLock { $0 }?(message)
        #endif
        let status = transport.status
        guard status.hasWatchApp, let payload = Self.encoded(message) else { return }
        do {
            try transport.updateApplicationContext(payload)
        } catch {
            logger.failure("Contexte de la montre non mis à jour", error)
        }
        if status.isReachable { transport.sendMessage(payload) }
    }

    // MARK: - Depuis la montre

    /// La commande passe par la file du service, qui l'applique et rend l'état à jour ; l'écran ouvert relit ensuite la séance,
    /// sans retenir la réponse. La demande d'état lit le snapshot dans la même file (`watchRequestedState`) : il n'y a pas de
    /// séance « pas encore restaurée » à craindre, le snapshot enregistré fait foi dès le lancement.
    /// Un snapshot illisible donne une réponse vide, jamais « aucune séance ».
    func reply(to payload: Data?) async -> Data? {
        guard let inbox = inbox.withLock({ $0 }) else { return nil }
        let state: WatchSessionState?
        do {
            switch WatchCodec.decode(payload) {
            case let .message(.command(command, workout)):
                state = try await inbox.service.applyFromWatch(command, workout: workout)
                Task { await self.notifySessionChange() }
            case let .message(.requestState(workout)):
                state = try await inbox.service.watchRequestedState(workout: workout)
            case let .unsupportedVersion(version):
                logger.error("Message de la montre en version \(version, privacy: .public), inconnue")
                state = try await inbox.service.watchState()
            case .unreadable, .message:
                state = try await inbox.service.watchState()
            }
        } catch {
            logger.failure("Séance non relue pour la montre", error)
            return nil
        }
        return Self.encoded(.state(state))
    }

    /// Le compte rendu Santé de la montre : la passation relie son entraînement (ou écrit celui de l'iPhone s'il est jeté) ; la
    /// FC, s'il y en a, reste en mémoire pour le récap. Puis l'écran ouvert relit la séance.
    func receive(userInfo payload: Data?) async {
        guard let inbox = inbox.withLock({ $0 }) else { return }
        switch WatchCodec.decode(payload) {
        case let .message(.workoutReport(report)):
            if let summary = await inbox.handoff?.receive(report) {
                inbox.heartRates.record(summary, for: report.sessionID)
            }
            await notifySessionChange()
        case let .unsupportedVersion(version):
            logger.error("Compte rendu de la montre en version \(version, privacy: .public), inconnue")
        case .unreadable, .message:
            break
        }
    }

    /// L'état d'une séance en cours part dès que la montre peut le recevoir ; sans séance (ou snapshot illisible), rien.
    func watchLinkChanged() async {
        for continuation in linkObservers.withLock({ Array($0.values) }) { continuation.yield() }
        guard let inbox = inbox.withLock({ $0 }), transport.status.hasWatchApp else { return }
        do {
            guard let state = try await inbox.service.watchState() else { return }
            publish(.state(state))
        } catch {
            logger.failure("Séance non relue pour la montre", error)
        }
    }

    private func notifySessionChange() async {
        let handler = sessionChanged.withLock { $0 }
        await handler?()
    }

    private static func encoded(_ message: WatchMessage) -> Data? {
        logger.attempt("Message pour la montre non encodé") { try WatchCodec.encode(message) }
    }
}

/// La FC du compte rendu de la montre, pour le récap (spec V2c §5.7) : en mémoire seulement, jamais dans le snapshot, dans la
/// séance synchronisée ni dans les préférences. Le récap de la séance la lit par l'identifiant de la séance ; elle disparaît
/// avec l'app.
final class RecapHeartRates: WatchHeartRateSource {
    private struct State {
        var summaries: [UUID: WorkoutHeartRateSummary] = [:]
        /// Les récaps ouverts qui attendent le compte rendu de leur séance.
        var watchers: [UUID: [UUID: AsyncStream<WorkoutHeartRateSummary>.Continuation]] = [:]
    }

    private let state = Mutex(State())

    func record(_ summary: WorkoutHeartRateSummary, for sessionID: UUID) {
        state.withLock {
            $0.summaries[sessionID] = summary
            for continuation in $0.watchers[sessionID]?.values ?? [:].values { continuation.yield(summary) }
        }
    }

    func summary(for sessionID: UUID) -> WorkoutHeartRateSummary? {
        state.withLock { $0.summaries[sessionID] }
    }

    /// La FC déjà connue, puis chaque nouvelle tant que le flux est suivi.
    func summaries(for sessionID: UUID) -> AsyncStream<WorkoutHeartRateSummary> {
        AsyncStream { continuation in
            let token = UUID()
            state.withLock {
                if let known = $0.summaries[sessionID] { continuation.yield(known) }
                $0.watchers[sessionID, default: [:]][token] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.state.withLock {
                    $0.watchers[sessionID]?.removeValue(forKey: token)
                    if $0.watchers[sessionID]?.isEmpty == true { $0.watchers[sessionID] = nil }
                }
            }
        }
    }
}

// MARK: - WatchConnectivity

/// `WCSession` sous le pont. Ses rappels arrivent sur une file d'arrière-plan : chaque message passe au pont dans une tâche, et
/// la réponse n'est donnée qu'une fois. `WCSession` s'appelle depuis n'importe quel fil ; le destinataire, seul état mutable, est
/// gardé par un `Mutex`, d'où `@unchecked Sendable`.
final class WatchConnectivitySession: NSObject, WCSessionDelegate, WatchTransport, @unchecked Sendable {
    private let session: WCSession
    private let receiver = Mutex<(any WatchMessageReceiving)?>(nil)

    private init(session: WCSession) {
        self.session = session
    }

    /// `nil` quand l'appareil ne connaît pas l'Apple Watch (iPad) : le pont reste alors inerte.
    static func makeIfSupported() -> WatchConnectivitySession? {
        WCSession.isSupported() ? WatchConnectivitySession(session: .default) : nil
    }

    /// `isPaired` et `isWatchAppInstalled` ne valent quelque chose qu'une fois la session activée.
    var status: WatchLinkStatus {
        guard session.activationState == .activated else { return .unavailable }
        return WatchLinkStatus(isActivated: true, isPaired: session.isPaired, isWatchAppInstalled: session.isWatchAppInstalled,
                               isReachable: session.isReachable)
    }

    func activate(receiver: any WatchMessageReceiving) {
        self.receiver.withLock { $0 = receiver }
        session.delegate = self
        session.activate()
    }

    func updateApplicationContext(_ payload: Data) throws {
        try session.updateApplicationContext([WatchCodec.key: payload])
    }

    func sendMessage(_ payload: Data) {
        session.sendMessage([WatchCodec.key: payload], replyHandler: nil) { error in
            logger.failure("État non envoyé à la montre", error)
        }
    }

    func transferUserInfo(_ payload: Data) {
        session.transferUserInfo([WatchCodec.key: payload])
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        if let error { logger.failure("Session WatchConnectivity non activée", error) }
        guard activationState == .activated else { return }
        notifyLinkChanged()
    }

    /// Montre jumelée ou non, app montre installée ou non.
    func sessionWatchStateDidChange(_ session: WCSession) {
        notifyLinkChanged()
    }

    private func notifyLinkChanged() {
        guard let receiver = receiver.withLock({ $0 }) else { return }
        Task { await receiver.watchLinkChanged() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Changement de montre : la session se réactive pour la nouvelle.
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        let payload = message[WatchCodec.key] as? Data
        let reply = WatchReply(replyHandler)
        guard let receiver = receiver.withLock({ $0 }) else { return reply.send(nil) }
        Task { reply.send(await receiver.reply(to: payload)) }
    }

    /// Livré même app suspendue, dans l'ordre. Le traitement (relier ou écrire l'entraînement) tient dans une activité qui
    /// retarde la suspension de l'app ; si le système la coupe quand même, le rattrapage de la passation retrouve l'entraînement
    /// de la montre dans Santé (spec §5.6), seule la FC du récap est perdue.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        let payload = userInfo[WatchCodec.key] as? Data
        guard let receiver = receiver.withLock({ $0 }) else { return }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Compte rendu Santé de la montre") { expired in
            // Le bloc tient l'activité tant qu'il ne rend pas la main : il attend la fin du traitement. Un second appel avec
            // `expired` annonce la suspension ; il n'y a rien à interrompre, le traitement reprend avec l'app.
            guard !expired else { return }
            let done = DispatchSemaphore(value: 0)
            Task {
                await receiver.receive(userInfo: payload)
                done.signal()
            }
            done.wait()
        }
    }
}

/// Le gestionnaire de réponse de WatchConnectivity n'est pas `Sendable` ; il est appelé une seule fois, le verrou y veille.
final class WatchReply: @unchecked Sendable {
    private let handler: ([String: Any]) -> Void
    private let sent = Mutex(false)

    init(_ handler: @escaping ([String: Any]) -> Void) {
        self.handler = handler
    }

    func send(_ payload: Data?) {
        guard sent.withLock({ sent in
            defer { sent = true }
            return !sent
        }) else { return }
        handler(payload.map { [WatchCodec.key: $0] } ?? [:])
    }
}
