import Foundation
import ProfileFeature
import PulseDomain
import PulseServices

// MARK: - Apple Watch

extension AppDependencies {
    /// Les adaptateurs de la montre, qui changent entre l'app réelle, les modes des tests d'interface et les tests.
    struct WatchAdapters {
        var transport: any WatchTransport
        var launcher: any WatchAppLaunching

        /// WatchConnectivity quand l'appareil connaît l'Apple Watch ; sinon (iPad) le pont reste inerte.
        static func live() -> WatchAdapters {
            if let session = WatchConnectivitySession.makeIfSupported() {
                return WatchAdapters(transport: session, launcher: HealthKitWatchAppLauncher())
            }
            return stubs
        }

        /// Aucune session WatchConnectivity ni ouverture de l'app montre réelles.
        static var stubs: WatchAdapters {
            WatchAdapters(transport: UnavailableWatchTransport(), launcher: NoWatchAppLauncher())
        }
    }

    /// La montre de l'app, assemblée une fois au lancement (spec V2c).
    struct WatchDependencies: Sendable {
        /// La seconde vue de la séance en direct : donné à `ActiveSessionService`, qui lui seul publie, et à l'exportateur
        /// Santé, qui lui confie les suppressions.
        let bridge: WatchConnectivityBridge
        /// « Ouvrir Pulse sur la montre au début d'une séance », dans la suite de préférences que la suppression totale vide.
        let preferences: any WatchPreferencesStore
        /// La FC des comptes rendus de la montre, en mémoire, pour le récap.
        let heartRates: RecapHeartRates
        /// Qui écrit l'entraînement Santé, de la montre ou de l'iPhone ; `nil` sans Apple Santé. Rattrapée au lancement et
        /// après chaque passage du jour.
        let handoff: WatchHealthHandoff?

        /// L'écriture des séances dans Apple Santé, qui confie au pont les suppressions d'entraînements écrits par la montre ;
        /// `nil` sans écrivain dans le câblage. Le service de séance la reçoit.
        let health: HealthWorkoutExporter?
        private let transport: any WatchTransport

        /// Le pont, l'exportateur Santé et les passations ; le service de séance s'y branche après sa construction
        /// (`connect`). Préférences et passations vivent dans la suite de préférences du câblage, que la suppression totale vide.
        init(_ wiring: Wiring, workouts: any WorkoutRepository, profiles: any ProfileRepository,
             measurements: any BodyMeasurementRepository) {
            let preferences = UserDefaultsWatchPreferencesStore(suiteName: wiring.defaultsSuite)
            transport = wiring.watch.transport
            let bridge = WatchConnectivityBridge(transport: transport, launcher: wiring.watch.launcher, preferences: preferences)
            let health = AppDependencies.healthExporter(wiring, workouts, profiles, measurements, watchDeletion: bridge)
            self.bridge = bridge
            self.preferences = preferences
            self.health = health
            heartRates = RecapHeartRates()
            if let health, let writer = wiring.healthWriter {
                handoff = WatchHealthHandoff(exporter: health, writer: writer, workouts: workouts,
                                             store: UserDefaultsWatchHandoffStore(suiteName: wiring.defaultsSuite), now: wiring.now)
            } else {
                handoff = nil
            }
        }

        /// Branche le service de séance sur les messages de la montre.
        func connect(_ service: ActiveSessionService) {
            bridge.connect(service: service, handoff: handoff, heartRates: heartRates)
        }

        /// Au lancement, avant toute intention : la montre peut réveiller l'app en arrière-plan. `onSessionChange` suit chaque
        /// commande et chaque compte rendu de la montre.
        func activate(onSessionChange: @escaping @Sendable () async -> Void) {
            bridge.onSessionChange(onSessionChange)
            transport.activate(receiver: bridge)
        }
    }
}

/// Sans montre : rien ne part, aucun message n'arrive.
struct UnavailableWatchTransport: WatchTransport {
    var status: WatchLinkStatus { .unavailable }
    func activate(receiver: any WatchMessageReceiving) {}
    func updateApplicationContext(_ payload: Data) throws {}
    func sendMessage(_ payload: Data) {}
    func transferUserInfo(_ payload: Data) {}
}

/// Ce que les Réglages voient de la montre : l'état de WatchConnectivity (jumelage, installation) et la préférence d'ouverture de
/// l'app montre, la même que lit le pont.
struct WatchSettingsAdapter: WatchSettingsLink {
    let bridge: WatchConnectivityBridge
    let preferences: any WatchPreferencesStore

    var installState: WatchInstallState {
        let status = bridge.status
        guard status.isPaired else { return .notPaired }
        return status.isWatchAppInstalled ? .installed : .notInstalled
    }

    var opensWatchAppOnStart: Bool { preferences.opensWatchAppOnStart }

    func setOpensWatchAppOnStart(_ on: Bool) {
        preferences.setOpensWatchAppOnStart(on)
    }

    func changes() -> AsyncStream<Void> {
        bridge.linkChanges()
    }
}
