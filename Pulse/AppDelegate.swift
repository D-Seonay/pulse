import AppIntents
import HealthKit
import HealthKitUI
import LiveSessionFeature
import PulseDesignSystem
import PulsePersistence
import PulseServices
import UIKit
import UserNotifications

/// Assembles the app at launch, before any scene: Apple Health can wake it in the background, with no interface,
/// to compute the morning score and announce it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let dependencies = AppDependencies.live()
    let router = AppRouter()
    /// The Live Activity buttons, wired before any scene: a button can wake the app in the background.
    private(set) lazy var sessionIntents = SessionIntentWiring(service: dependencies.liveSession,
                                                               runService: dependencies.run.service)
    /// The notification center does not retain its delegate: the app keeps it.
    private var notificationRouter: NotificationRouter?
    /// MetricKit crash and hang reports, kept on the iPhone for the Diagnostic screen.
    private let metricKitReports = MetricKitReportCollector()
    /// The shared background pass of the day (#214): the three callbacks of an Apple Health delivery (HRV, resting heart rate,
    /// sleep) and the unlock start only one, instead of stacking three.
    private lazy var backgroundPass: SharedPass = { [dependencies] in
        // The background state is checked again when the pass starts: if it waited behind another, it does not run if
        // the app came back to the foreground in the meantime, where it reads by itself.
        // Without an open store, the pass would read and write an empty fallback store (#216): it does not run.
        SharedPass(shouldRun: { await Self.runsBackgroundPass(dependencies) }, operation: { await Self.refreshInBackground(dependencies) })
    }()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Before any text: the shared weight unit, while waiting for the profile to be read.
        SharedWeightUnit.restore()
        let now = dependencies.now
        // The tabs' session, set on `sessionIntents` by the root: without it, no session screen sees the rest.
        let notificationRouter = NotificationRouter(
            router: router, supplements: dependencies.supplementService, checkIns: dependencies.checkInReminders,
            storageUnavailable: dependencies.isStorageUnavailable,
            sessionWatchesRestEnd: { [weak self] in self?.sessionIntents.coordinator?.isWatchingRestEnd(at: now()) ?? false })
        UNUserNotificationCenter.current().delegate = notificationRouter
        UNUserNotificationCenter.current().setNotificationCategories(
            UserNotificationScheduler.supplementCategories.union(UserNotificationScheduler.checkInCategories))
        self.notificationRouter = notificationRouter
        sessionIntents.install()
        MixedIntentWiring.install(service: dependencies.mixed.service)
        PulseTips.configure(hidesAll: Self.hidesTips)
        metricKitReports.start()
        installShortcuts()
        let backgroundPass = backgroundPass
        dependencies.backgroundDelivery?.start {
            // The open app reads by itself in the foreground: a background read would announce it while the user is looking at it.
            guard await Self.isInBackground() else { return }
            // Each callback waits for the end of the pass it shares: HealthKit is notified for each one.
            await backgroundPass.run()
        }
        // Exports from a previous session do not stay on the iPhone until the next export (#216), nor do the body photo
        // archives and the GPX files (#288). Only those from before this launch: an export started right away stays intact.
        let launchedAt = Date()
        Task.detached(priority: .utility) {
            SwiftDataExporter.removeLeftoverExports(in: [SwiftDataExporter.exportsDirectory, BodyPhotoService.exportDirectory,
                                                         RunGPXFile.directory], before: launchedAt)
        }
        return true
    }

    /// After a crash during a run or a mixed day, the system relaunches the app so it resumes the HealthKit workout still
    /// active: the session whose draft exists takes it back, by the same path as the root's resume offer, which then attaches
    /// it to the draft (spec V2a §5.4). Only that session's recorder asks HealthKit: a single recovery call, which the root's
    /// offer then shares inside the same recorder. A mixed day's draft is read first (no HealthKit call); without one, the
    /// run's recorder recovers, as before. The scene stays SwiftUI's.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if options.shouldHandleActiveWorkoutRecovery {
            let mixed = dependencies.mixed
            let runHealthSession = dependencies.run.healthSession
            Task {
                if await mixed.service.recoveryOffer() != nil {
                    _ = await mixed.healthSession?.recoverActiveSession()
                } else {
                    _ = await runHealthSession?.recoverActiveSession()
                }
            }
        }
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    /// The app stays in portrait; only the full-screen rest timer allows landscape, to read it with the phone lying
    /// flat (issue #184). The Info.plist lists landscape so that this setting can open it.
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        LiveSessionOrientation.supported
    }

    /// A delivery received with the iPhone locked could not read anything: the read is redone at unlock.
    func applicationProtectedDataDidBecomeAvailable(_ application: UIApplication) {
        guard Self.isInBackground() else { return }
        let backgroundPass = backgroundPass
        Task { await backgroundPass.run() }
    }

    /// The day's background pass, then the supplement and bedtime reminders: the pass's anti-interference rules may have
    /// moved a session, and with it the reminders of training days. The check-in reminder follows the watch measurements
    /// the pass just read. A pass that did not run (onboarding not finished) does not touch the reminders.
    private static func refreshInBackground(_ dependencies: AppDependencies) async {
        let refresh = await dependencies.refresher.refresh(origin: .background)
        guard refresh.profile?.onboardingCompletedAt != nil else { return }
        await dependencies.supplementService.rescheduleReminders()
        await dependencies.bedtimeReminderService.reschedule()
        await dependencies.checkInReminders.reschedule()
    }

    /// The Siri shortcuts read the app's dependencies and router, set before an intent runs; the supplement names
    /// are given to Siri for phrases like « J'ai pris ma créatine ».
    private func installShortcuts() {
        let dependencies = dependencies
        let router = router
        AppDependencyManager.shared.add(dependency: { dependencies })
        AppDependencyManager.shared.add(dependency: { router })
        PulseShortcuts.updateAppShortcutParameters()
    }

    /// UI tests (`-PulseStore`) and app-hosted tests see no TipKit tip (issue #100).
    private static var hidesTips: Bool {
        #if DEBUG
        let processInfo = ProcessInfo.processInfo
        return LaunchOptions.parse(processInfo.arguments).hidesTips || processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        return false
        #endif
    }

    /// The background pass runs in the background, and only on the real store.
    private static func runsBackgroundPass(_ dependencies: AppDependencies) async -> Bool {
        guard !dependencies.isStorageUnavailable else { return false }
        return await isInBackground()
    }

    private static func isInBackground() -> Bool {
        UIApplication.shared.applicationState == .background
    }
}
