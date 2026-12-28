import Foundation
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

    // MARK: Program link

    /// A program link asks for the sheet of the received program with what follows `#`, and leaves the tab where it is:
    /// the page of the site in French, the English one, and the « J'ai déjà Pulse » button on the scheme of the app.
    @Test(arguments: [
        "https://pulserecovery.app/p#v1.abc",
        "https://pulserecovery.app/en/p#v1.abc",
        "fr.seonay.pulse://program#v1.abc"
    ])
    func programLinkAsksForTheReceivedProgram(address: String) throws {
        let router = AppRouter()
        router.selectedTab = .stats
        let url = try #require(URL(string: address))
        router.open(url)
        #expect(router.sharedProgram?.fragment == "v1.abc")
        #expect(router.selectedTab == .stats)
    }

    /// Each link is a new request: the sheet of the first one gives way to the second.
    @Test func aSecondProgramLinkReplacesTheFirst() throws {
        let router = AppRouter()
        let firstLink = try #require(URL(string: "https://pulserecovery.app/p#v1.first"))
        let secondLink = try #require(URL(string: "https://pulserecovery.app/p#v1.second"))
        router.open(firstLink)
        let first = try #require(router.sharedProgram)
        router.open(secondLink)
        let second = try #require(router.sharedProgram)
        #expect(second.fragment == "v1.second")
        #expect(second.id != first.id)
    }

    /// A newcomer who taps the link during onboarding gets the sheet when onboarding ends: the request outlives the
    /// others, the week recap among them.
    @Test func theReceivedProgramSurvivesTheDropOfPendingRequests() throws {
        let router = AppRouter()
        let url = try #require(URL(string: "https://pulserecovery.app/p#v1.abc"))
        router.open(url)
        router.open(.weekReview)
        let request = try #require(router.sharedProgram)
        router.dropPendingRequests()
        #expect(router.weekReview == nil)
        #expect(router.sharedProgram == request)
    }

    /// The address of the page without a program still opens the sheet, which says that the link is incomplete.
    @Test func programAddressWithoutFragmentAsksForAnEmptyRequest() throws {
        let router = AppRouter()
        let url = try #require(URL(string: "https://pulserecovery.app/p"))
        router.open(url)
        #expect(router.sharedProgram?.fragment == "")
    }

    /// A link never interrupts a workout: the request waits while a session, a run or a past-session entry covers the
    /// tabs, and while the week recap is up. It is still there afterwards.
    @Test func theReceivedProgramWaitsBehindWhatCoversTheTabs() throws {
        let router = AppRouter()
        let url = try #require(URL(string: "https://pulserecovery.app/p#v1.abc"))
        router.open(url)
        let request = try #require(router.sharedProgram)
        #expect(router.presentableSharedProgram(isCovered: true) == nil)
        #expect(router.presentableSharedProgram(isCovered: false) == request)
        router.open(.weekReview)
        #expect(router.presentableSharedProgram(isCovered: false) == nil)
        router.weekReview = nil
        #expect(router.presentableSharedProgram(isCovered: false) == request)
    }

    /// Without a link, there is nothing to present.
    @Test func nothingToPresentWithoutAProgramLink() {
        #expect(AppRouter().presentableSharedProgram(isCovered: false) == nil)
    }

    /// The links of the widgets and controls keep working through the same entry.
    @Test func widgetLinkStillOpensItsTab() throws {
        let router = AppRouter()
        let url = try #require(URL(string: "fr.seonay.pulse://planning"))
        router.open(url)
        #expect(router.selectedTab == .planning)
        #expect(router.sharedProgram == nil)
    }

    /// Another page of the site, opened in the app by mistake, changes nothing.
    @Test func anotherPageOfTheSiteDoesNothing() throws {
        let router = AppRouter()
        router.selectedTab = .stats
        let url = try #require(URL(string: "https://pulserecovery.app/guides"))
        router.open(url)
        #expect(router.selectedTab == .stats)
        #expect(router.sharedProgram == nil)
    }
}
