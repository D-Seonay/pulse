import CoreLocation
import Foundation
import PulseDomain

/// La localisation de la course au-dessus de CoreLocation (spec V2a) : les mises à jour en direct réglées pour le sport, et une
/// session d'arrière-plan gardée pendant le suivi d'une course, pour qu'elle continue écran verrouillé avec l'autorisation
/// « lorsque l'app est active ». Les points partent tels quels : le filtre de précision et de vitesse est celui de
/// `RunTrackBuilder`. Les mises à jour sans position partent aussi, comme états : « immobile » et « indisponible ».
///
/// La session d'arrière-plan affiche la flèche de localisation : elle s'ouvre au premier `start(keepsRunningInBackground: true)`
/// et dure jusqu'au `stop()` ou à un départ sans arrière-plan (`RunBackgroundSessionStep`). Un départ avec arrière-plan alors
/// qu'elle est ouverte (le GPS relancé en pleine course, souvent écran verrouillé) la garde et ne relance que les mises à jour :
/// iOS n'active une nouvelle session qu'au premier plan (#279). Un arrêt arrivé pendant qu'un départ attendait le fil principal
/// l'emporte.
actor CoreLocationRunTracker: RunLocationTracking {
    private var updates: Task<Void, Never>?
    private var background: CLBackgroundActivitySession?
    private var continuation: AsyncStream<RunLocationEvent>.Continuation?
    /// Avance à chaque départ et à chaque arrêt : un départ repris après son attente sait qu'un appel plus récent l'a remplacé.
    private var generation = 0

    func authorization() async -> RunLocationAuthorization {
        await LocationPermission.shared.state()
    }

    /// Service de localisation coupé dans les réglages : la demande n'aurait jamais de réponse, la course part sans position. La
    /// lecture se fait ici, hors du fil principal, qu'elle peut bloquer.
    func requestAuthorization() async -> RunLocationAuthorization {
        guard CLLocationManager.locationServicesEnabled() else { return .denied }
        return await LocationPermission.shared.request()
    }

    func isAccuracyReduced() async -> Bool {
        await LocationPermission.shared.isAccuracyReduced()
    }

    /// Remplace un suivi déjà démarré : le flux précédent se termine, la session d'arrière-plan ouverte est gardée si ce départ
    /// en veut une. L'acteur est réentrant pendant la création de la session sur le fil principal : un arrêt ou un autre départ
    /// arrivé entre-temps l'emporte, et ce départ rend un flux déjà terminé sans rien garder.
    func start(keepsRunningInBackground: Bool) async -> AsyncStream<RunLocationEvent> {
        generation += 1
        let token = generation
        let step = RunBackgroundSessionStep.onStart(hasSession: background != nil,
                                                    keepsRunningInBackground: keepsRunningInBackground)
        var created: CLBackgroundActivitySession?
        if step == .create { created = await MainActor.run { CLBackgroundActivitySession() } }
        guard token == generation else {
            created?.invalidate()
            return AsyncStream { $0.finish() }
        }
        stopUpdates()
        apply(step, created: created)
        let (stream, continuation) = AsyncStream.makeStream(of: RunLocationEvent.self)
        self.continuation = continuation
        updates = Task.detached {
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard !Task.isCancelled else { break }
                    // Une mise à jour sans position dit l'état du service : immobile (les points sont suspendus, le signal
                    // n'est pas perdu) ou position indisponible. Le service de course en a besoin pour ne pas confondre.
                    let unavailable = update.locationUnavailable || update.authorizationDenied
                        || update.authorizationDeniedGlobally || update.authorizationRestricted || update.insufficientlyInUse
                    let point = update.location.map(Self.point(from:))
                    for event in Self.events(point: point, stationary: update.stationary, unavailable: unavailable) {
                        continuation.yield(event)
                    }
                }
                // Un arrêt demandé annule la tâche ; sans annulation, c'est le système qui a fermé le flux.
                if !Task.isCancelled { logger.error("Flux de localisation de la course terminé par le système") }
            } catch {
                if !Task.isCancelled { logger.failure("Flux de localisation de la course interrompu", error) }
            }
            continuation.finish()
        }
        return stream
    }

    func stop() async {
        generation += 1
        stopUpdates()
        endBackgroundSession()
    }

    /// Arrête les mises à jour de position et termine leur flux ; la session d'arrière-plan reste.
    private func stopUpdates() {
        updates?.cancel()
        updates = nil
        continuation?.finish()
        continuation = nil
    }

    /// Garde, ouvre ou ferme la session d'arrière-plan selon `step` ; `created` est celle ouverte pour `.create`.
    private func apply(_ step: RunBackgroundSessionStep, created: CLBackgroundActivitySession?) {
        switch step {
        case .keep, .none: break
        case .create: background = created
        case .end: endBackgroundSession()
        }
    }

    private func endBackgroundSession() {
        background?.invalidate()
        background = nil
    }

    /// Ce qu'une mise à jour de CoreLocation devient pour le service : son point s'il y en a un, puis « immobile » si le
    /// système le dit ; sans point, « indisponible » l'emporte sur « immobile ». Une mise à jour sans rien de tout cela (demande
    /// d'autorisation en cours…) ne livre rien.
    static func events(point: RunTrackPoint?, stationary: Bool, unavailable: Bool) -> [RunLocationEvent] {
        if let point { return stationary ? [.point(point), .stationary] : [.point(point)] }
        if unavailable { return [.unavailable] }
        return stationary ? [.stationary] : []
    }

    /// Une précision verticale négative dit que l'altitude n'est pas connue.
    static func point(from location: CLLocation) -> RunTrackPoint {
        let hasAltitude = location.verticalAccuracy >= 0
        return RunTrackPoint(timestamp: location.timestamp, latitude: location.coordinate.latitude,
                             longitude: location.coordinate.longitude, altitude: hasAltitude ? location.altitude : nil,
                             horizontalAccuracy: location.horizontalAccuracy,
                             verticalAccuracy: hasAltitude ? location.verticalAccuracy : nil)
    }
}

/// L'autorisation de localisation, lue et demandée sur le fil principal, où vit le `CLLocationManager` et son délégué. La
/// demande attend la réponse de l'utilisateur.
@MainActor
private final class LocationPermission: NSObject, CLLocationManagerDelegate {
    static let shared = LocationPermission()

    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<RunLocationAuthorization, Never>] = []

    override private init() {
        super.init()
        manager.delegate = self
    }

    func state() -> RunLocationAuthorization {
        Self.authorization(manager.authorizationStatus)
    }

    /// « Position exacte » coupée pour Pulse dans les réglages : seule une position approximative est livrée.
    func isAccuracyReduced() -> Bool {
        manager.accuracyAuthorization == .reducedAccuracy
    }

    func request() async -> RunLocationAuthorization {
        guard manager.authorizationStatus == .notDetermined else { return state() }
        // Sans texte d'explication, le système ne montre jamais la demande : elle n'aurait pas de réponse.
        guard Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil else { return .denied }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if waiters.count == 1 { manager.requestWhenInUseAuthorization() }
        }
    }

    /// Appelé à la création du gestionnaire puis à chaque changement : seule une réponse réveille la demande en attente.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let state = state()
            guard state != .notDetermined, !waiters.isEmpty else { return }
            let answered = waiters
            waiters = []
            for waiter in answered { waiter.resume(returning: state) }
        }
    }

    static func authorization(_ status: CLAuthorizationStatus) -> RunLocationAuthorization {
        switch status {
        case .notDetermined: .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: .authorized
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }
}
