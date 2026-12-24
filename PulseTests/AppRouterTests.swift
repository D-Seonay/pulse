@testable import Pulse
import PulseDomain
import Testing
import UserNotifications

@MainActor
@Suite struct AppRouterTests {
    @Test func openingTodaySelectsTheTab() {
        let router = AppRouter()
        router.selectedTab = .profile
        router.open(.today)
        #expect(router.selectedTab == .today)
    }

    /// A link to Today closes the Supplements screen and makes the « Pourquoi » screen close.
    @Test func openingTodayPopsThePushedScreens() {
        let router = AppRouter()
        router.open(.supplements)
        #expect(router.isShowingSupplements)
        let version = router.todayRootVersion
        router.open(.today)
        #expect(!router.isShowingSupplements)
        #expect(router.todayRootVersion == version + 1)
    }

    /// The photo reminder opens the Profile tab and asks for the Body photos screen, which keeps its lock.
    @Test func bodyPhotosLinkOpensProfileAndAsksForThePhotos() {
        let router = AppRouter()
        router.open(.bodyPhotos)
        #expect(router.selectedTab == .profile)
        #expect(router.opensBodyPhotos)
        #expect(!router.isShowingSupplements)
    }

    /// The photo reminder says nothing about the subject on the Lock Screen and has no image.
    @Test func bodyPhotoReminderIsNeutral() {
        let content = UserNotificationScheduler.bodyPhotoContent()
        #expect(content.attachments.isEmpty)
        #expect(content.body.isEmpty && content.subtitle.isEmpty)
        #expect(!content.title.localizedCaseInsensitiveContains("corps"))
        #expect(NotificationRouter.link(from: content.userInfo) == .bodyPhotos)
    }

    @Test func planningLinkSelectsThePlanningTab() {
        let router = AppRouter()
        router.open(.planning)
        #expect(router.selectedTab == .planning)
        #expect(!router.pendingSessionStart)
    }

    /// The « Séance du jour » control opens Today and leaves a start request for the tabs.
    @Test func startSessionLinkOpensTodayAndAsksForTheSession() {
        let router = AppRouter()
        router.selectedTab = .stats
        router.open(.startSession)
        #expect(router.selectedTab == .today)
        #expect(router.pendingSessionStart)
        #expect(router.sessionStartRequests == 1)
    }

    /// « Voir pourquoi » of the Siri shortcut: Today without the Supplements screen, without changing the version that would close
    /// the requested « Pourquoi » screen.
    @Test func whyLinkOpensTodayAndAsksForTheWhyScreen() {
        let router = AppRouter()
        router.open(.supplements)
        router.selectedTab = .stats
        let version = router.todayRootVersion
        router.open(.why)
        #expect(router.selectedTab == .today)
        #expect(!router.isShowingSupplements)
        #expect(router.todayRootVersion == version)
        #expect(router.pendingWhy)
        #expect(router.whyRequests == 1)
    }

    /// A bedtime reminder tapped: Today without the Supplements screen, then the Night screen requested; the request is forgotten
    /// with the others.
    @Test func nightLinkOpensTodayAndAsksForTheNightScreen() {
        let router = AppRouter()
        router.open(.supplements)
        router.selectedTab = .stats
        router.open(.night)
        #expect(router.selectedTab == .today)
        #expect(!router.isShowingSupplements)
        #expect(router.pendingNight)
        #expect(router.nightRequests == 1)
        router.dropPendingRequests()
        #expect(!router.pendingNight)
    }

    /// « Lancer une course » leaves a run request for the tabs, without changing tab.
    @Test func runLinkAsksForTheRun() {
        let router = AppRouter()
        router.selectedTab = .stats
        router.open(.run)
        #expect(router.selectedTab == .stats)
        #expect(router.pendingRunStart)
        #expect(router.runStartRequests == 1)
    }

    @Test func pendingRequestsAreDroppedTogether() {
        let router = AppRouter()
        router.open(.startSession)
        router.open(.why)
        router.open(.run)
        router.dropPendingRequests()
        #expect(!router.pendingSessionStart)
        #expect(!router.pendingWhy)
        #expect(!router.pendingRunStart)
    }

    @Test func notificationLinkDefaultsToToday() {
        #expect(NotificationRouter.link(from: ["link": "today"]) == .today)
        #expect(NotificationRouter.link(from: [:]) == .today)
    }

    @Test func morningNotificationStaysSilentWhileTheAppIsOpen() {
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.morningScoreIdentifier).isEmpty)
        #expect(NotificationRouter.presentationOptions(forIdentifier: "other") == [.banner, .sound])
    }
}
