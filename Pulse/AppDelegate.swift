import AppIntents
import HealthKit
import HealthKitUI
import LiveSessionFeature
import PulseDesignSystem
import PulsePersistence
import PulseServices
import UIKit
import UserNotifications

/// Assemble l'app au lancement, avant toute scène : Apple Santé peut la réveiller en arrière-plan, sans interface,
/// pour calculer le score du matin et l'annoncer.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let dependencies = AppDependencies.live()
    let router = AppRouter()
    /// Les boutons de la Live Activity, branchés avant toute scène : un bouton peut réveiller l'app en arrière-plan.
    private(set) lazy var sessionIntents = SessionIntentWiring(service: dependencies.liveSession,
                                                               runService: dependencies.run.service)
    /// Le centre de notifications ne retient pas son délégué : c'est l'app qui le garde.
    private var notificationRouter: NotificationRouter?
    /// Les rapports de plantage et de lenteur de MetricKit, gardés sur l'iPhone pour l'écran Diagnostic.
    private let metricKitReports = MetricKitReportCollector()
    /// Le passage du jour en arrière-plan, partagé (#214) : les trois rappels d'une livraison Apple Santé (VFC, FC de repos,
    /// sommeil) et le déverrouillage n'en lancent qu'un, au lieu d'en empiler trois.
    private lazy var backgroundPass: SharedPass = { [dependencies] in
        // L'arrière-plan est retesté quand le passage commence : resté en attente derrière un autre, il ne tourne pas si
        // l'app est revenue au premier plan entre-temps, où elle lit elle-même.
        // Sans magasin ouvert, le passage lirait et écrirait un magasin de secours vide (#216) : il ne tourne pas.
        SharedPass(shouldRun: { await Self.runsBackgroundPass(dependencies) }, operation: { await Self.refreshInBackground(dependencies) })
    }()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Avant tout texte : l'unité de poids partagée, en attendant la lecture du profil.
        SharedWeightUnit.restore()
        let now = dependencies.now
        // La séance des onglets, posée sur `sessionIntents` par la racine : sans elle, aucun écran de séance ne voit le repos.
        let notificationRouter = NotificationRouter(
            router: router, supplements: dependencies.supplementService, checkIns: dependencies.checkInReminders,
            storageUnavailable: dependencies.isStorageUnavailable,
            sessionWatchesRestEnd: { [weak self] in self?.sessionIntents.coordinator?.isWatchingRestEnd(at: now()) ?? false })
        UNUserNotificationCenter.current().delegate = notificationRouter
        UNUserNotificationCenter.current().setNotificationCategories(
            UserNotificationScheduler.supplementCategories.union(UserNotificationScheduler.checkInCategories))
        self.notificationRouter = notificationRouter
        sessionIntents.install()
        PulseTips.configure(hidesAll: Self.hidesTips)
        metricKitReports.start()
        installShortcuts()
        let backgroundPass = backgroundPass
        dependencies.backgroundDelivery?.start {
            // L'app ouverte lit elle-même au premier plan : une lecture d'arrière-plan l'annoncerait pendant qu'on la regarde.
            guard await Self.isInBackground() else { return }
            // Chaque rappel attend la fin du passage qu'il partage : HealthKit est prévenu pour chacun.
            await backgroundPass.run()
        }
        // Les exports d'une session précédente ne restent pas sur l'iPhone jusqu'à l'export suivant (#216), ni les archives de
        // photos de corps et les GPX (#288). Seulement ceux d'avant ce lancement : un export lancé tout de suite reste intact.
        let launchedAt = Date()
        Task.detached(priority: .utility) {
            SwiftDataExporter.removeLeftoverExports(in: [SwiftDataExporter.exportsDirectory, BodyPhotoService.exportDirectory,
                                                         RunGPXFile.directory], before: launchedAt)
        }
        return true
    }

    /// Après un crash pendant une course, le système relance l'app pour qu'elle reprenne la séance HealthKit encore active : la
    /// séance de course la reprend, par le même chemin que l'offre de reprise de la racine, qui la rattache ensuite au brouillon
    /// (spec V2a §5.4). La scène reste celle de SwiftUI.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if options.shouldHandleActiveWorkoutRecovery, let runHealthSession = dependencies.run.healthSession {
            Task { _ = await runHealthSession.recoverActiveSession() }
        }
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    /// L'app reste en portrait ; seul le minuteur de repos en plein écran permet le paysage, pour le lire téléphone posé à
    /// l'horizontale (issue #184). L'Info.plist liste le paysage pour que ce réglage puisse l'ouvrir.
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        LiveSessionOrientation.supported
    }

    /// Une livraison reçue iPhone verrouillé n'a rien pu lire : la lecture est refaite au déverrouillage.
    func applicationProtectedDataDidBecomeAvailable(_ application: UIApplication) {
        guard Self.isInBackground() else { return }
        let backgroundPass = backgroundPass
        Task { await backgroundPass.run() }
    }

    /// Le passage du jour en arrière-plan, puis les rappels de compléments et du coucher : les règles anti-interférence du passage
    /// ont pu déplacer une séance, et avec elle les rappels des jours d'entraînement. Le rappel de check-in suit les mesures de
    /// montre que le passage vient de lire. Un passage qui n'a pas tourné (onboarding pas terminé) ne touche pas aux rappels.
    private static func refreshInBackground(_ dependencies: AppDependencies) async {
        let refresh = await dependencies.refresher.refresh(origin: .background)
        guard refresh.profile?.onboardingCompletedAt != nil else { return }
        await dependencies.supplementService.rescheduleReminders()
        await dependencies.bedtimeReminderService.reschedule()
        await dependencies.checkInReminders.reschedule()
    }

    /// Les raccourcis Siri lisent les dépendances et le routeur de l'app, posés avant qu'une intention ne s'exécute ; les noms
    /// des compléments sont donnés à Siri pour les phrases « J'ai pris ma créatine ».
    private func installShortcuts() {
        let dependencies = dependencies
        let router = router
        AppDependencyManager.shared.add(dependency: { dependencies })
        AppDependencyManager.shared.add(dependency: { router })
        PulseShortcuts.updateAppShortcutParameters()
    }

    /// Les tests d'interface (`-PulseStore`) et les tests hébergés par l'app ne voient aucune astuce TipKit (issue #100).
    private static var hidesTips: Bool {
        #if DEBUG
        let processInfo = ProcessInfo.processInfo
        return LaunchOptions.parse(processInfo.arguments).hidesTips || processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        return false
        #endif
    }

    /// Le passage d'arrière-plan tourne en arrière-plan, et seulement sur le vrai magasin.
    private static func runsBackgroundPass(_ dependencies: AppDependencies) async -> Bool {
        guard !dependencies.isStorageUnavailable else { return false }
        return await isInBackground()
    }

    private static func isInBackground() -> Bool {
        UIApplication.shared.applicationState == .background
    }
}
