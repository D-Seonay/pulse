import Foundation
import HealthKit
import PulseWatchLink
import UserNotifications
import WatchConnectivity
import WatchKit

/// Le délégué de l'app montre : il construit le modèle avec les vrais adaptateurs, active le lien avec l'iPhone dès le lancement
/// et ouvre la séance quand l'iPhone lance l'app (`startWatchApp`), à l'ouverture à la main ou après un plantage (spec V2c §4.2,
/// §5.5). Le modèle commence lui-même la séance HealthKit une fois l'état reçu et Santé autorisée : le délégué n'en démarre
/// jamais une seconde.
@MainActor
final class PulseWatchAppDelegate: NSObject, WKApplicationDelegate {
    let model: WatchSessionModel
    private let link: WatchConnectivityPhoneLink
    private let workout: HealthKitWatchWorkout
    private let notificationFilter: RestNotificationFilter
    /// Les réveils WatchConnectivity en arrière-plan, terminés une fois tout le contenu en attente livré et traité.
    private var connectivityTasks: [WKWatchConnectivityRefreshBackgroundTask] = []
    private var observations: [NSKeyValueObservation] = []

    override init() {
        let link = WatchConnectivityPhoneLink()
        let workout = HealthKitWatchWorkout()
        #if DEBUG
        let demo = WatchDemo.model()
        #else
        let demo: WatchSessionModel? = nil
        #endif
        let model = demo ?? WatchSessionModel(
            link: link, workout: workout, haptics: WatchKitHaptics(), announcer: VoiceOverAnnouncer(),
            deletions: UserDefaultsWatchDeletionStore(), now: Date.init, sleep: { try await Task.sleep(for: $0) }
        )
        self.link = link
        self.workout = workout
        self.model = model
        // Une séance suivie : un état en cours, sans fin. La montre vibre alors elle-même à la fin du repos.
        notificationFilter = RestNotificationFilter { [weak model] in
            guard let state = model?.state else { return false }
            return state.ending == nil
        }
        super.init()
        // Mode de démonstration des tests d'interface : ni WatchConnectivity ni HealthKit, le modèle parle aux doublures.
        guard demo == nil else { return }
        // Au plus tôt : un contexte ou une suppression livrés en arrière-plan trouvent le modèle branché.
        link.activate(delivering: model) { [weak self] in self?.completeConnectivityTasksIfDelivered() }
        observeConnectivity()
    }

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = notificationFilter
        Task { await model.launched() }
    }

    /// Au retour au premier plan, la montre est déverrouillée : les suppressions refusées par HealthKit sont retentées.
    func applicationDidBecomeActive() {
        Task { await model.deletePendingWorkouts() }
    }

    /// L'iPhone a lancé l'app pour sa séance : le modèle demande l'état, puis commence la séance HealthKit.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { await model.launched() }
    }

    /// Relance après un plantage pendant une séance : la séance HealthKit est rattachée, puis l'état redemandé.
    func handleActiveWorkoutRecovery() {
        Task {
            _ = await workout.recover()
            await model.launched()
        }
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let connectivity as WKWatchConnectivityRefreshBackgroundTask:
                connectivityTasks.append(connectivity)
            case let snapshot as WKSnapshotRefreshBackgroundTask:
                // L'écran affiché est celui du modèle, sans état propre à restaurer.
                snapshot.setTaskCompleted(restoredDefaultState: true, estimatedSnapshotExpiration: .distantFuture, userInfo: nil)
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
        completeConnectivityTasksIfDelivered()
    }

    // MARK: - Réveils WatchConnectivity

    /// Un réveil WatchConnectivity se termine quand la session est activée, n'a plus rien à livrer, et que le modèle a fini de
    /// traiter ce qu'elle a livré : une suppression HealthKit n'est pas coupée par la suspension de l'app.
    private func observeConnectivity() {
        let session = WCSession.default
        observations = [
            session.observe(\.activationState) { @Sendable [weak self] _, _ in
                Task { @MainActor in self?.completeConnectivityTasksIfDelivered() }
            },
            session.observe(\.hasContentPending) { @Sendable [weak self] _, _ in
                Task { @MainActor in self?.completeConnectivityTasksIfDelivered() }
            }
        ]
    }

    private func completeConnectivityTasksIfDelivered() {
        let session = WCSession.default
        guard !connectivityTasks.isEmpty, session.activationState == .activated, !session.hasContentPending,
              !link.hasDeliveriesInFlight else { return }
        connectivityTasks.forEach { $0.setTaskCompletedWithSnapshot(false) }
        connectivityTasks = []
    }
}
