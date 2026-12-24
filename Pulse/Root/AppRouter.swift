import Foundation
import Observation
import PulseDomain

/// The tab shown, chosen by the user, a widget link or a notification; the Supplements screen, opened by a tapped
/// reminder; the body Photos screen, opened by the photos reminder; and a counter that changes when the « Pris »
/// action of a reminder recorded an intake. A link to Today closes the screen pushed there; the « Séance du jour »
/// control also asks to start the session of the day. Siri shortcuts also ask for the « Pourquoi » screen of the score
/// and the start of the day's run; a tapped bedtime reminder asks for the Night screen, the Sunday one the week recap.
@MainActor
@Observable
final class AppRouter {
    var selectedTab: MainTabView.Item = .today
    var isShowingSupplements = false
    private(set) var supplementsVersion = 0
    /// Changes on each link to Today: the pushed « Pourquoi » screen closes.
    private(set) var todayRootVersion = 0
    /// Changes on each request to start the session of the day; `pendingSessionStart` says whether it is still to handle.
    private(set) var sessionStartRequests = 0
    /// True until the tabs have handled the « Séance du jour » control request (on a cold launch, they do not exist yet).
    var pendingSessionStart = false
    /// Changes on each request for the « Pourquoi » screen; `pendingWhy` says whether it is still to handle.
    private(set) var whyRequests = 0
    /// True until the tabs have handled the request for the « Pourquoi » screen.
    var pendingWhy = false
    /// Changes on each request for the Night screen; `pendingNight` says whether it is still to handle.
    private(set) var nightRequests = 0
    /// True until the tabs have handled the request for the Night screen (a tapped bedtime reminder).
    var pendingNight = false
    /// Changes on each run request; `pendingRunStart` says whether it is still to handle.
    private(set) var runStartRequests = 0
    /// True until the tabs have handled the « Lancer une course » request.
    var pendingRunStart = false
    /// True when a tapped photos reminder asks for the body Photos screen: the Profile tab goes there, then sets it back to false.
    var opensBodyPhotos = false
    /// The week recap to present as a sheet over the tabs: the tapped Sunday reminder, or the Today entry. Closing the
    /// sheet sets it back to `nil`.
    var weekReview: WeekReviewRequest?
    /// True when « Vérifier l'accès » in the Today check-in asks for the Apple Health diagnostics, presented as a sheet.
    /// Closing the sheet sets it back to false.
    var showsHealthDiagnostics = false

    func open(_ link: AppLink) {
        switch link {
        case .today: showTodayRoot()
        case .supplements:
            selectedTab = .today
            isShowingSupplements = true
        case .planning: selectedTab = .planning
        case .bodyPhotos:
            selectedTab = .profile
            opensBodyPhotos = true
        case .startSession:
            showTodayRoot()
            pendingSessionStart = true
            sessionStartRequests += 1
        case .why:
            // Without going through `showTodayRoot`: its version change would close the « Pourquoi » screen being requested.
            selectedTab = .today
            isShowingSupplements = false
            pendingWhy = true
            whyRequests += 1
        case .night:
            // Like « Pourquoi »: without `showTodayRoot`, which would close the pushed screen.
            selectedTab = .today
            isShowingSupplements = false
            pendingNight = true
            nightRequests += 1
        case .run:
            pendingRunStart = true
            runStartRequests += 1
        case .weekReview:
            weekReview = WeekReviewRequest(weekStart: nil)
        }
    }

    /// Forgets the pending requests: after onboarding, a request made during it does not launch anything minutes later.
    func dropPendingRequests() {
        pendingSessionStart = false
        pendingWhy = false
        pendingNight = false
        pendingRunStart = false
        weekReview = nil
    }

    /// An intake was just recorded outside the screen: the supplement views reload.
    func supplementsChanged() {
        supplementsVersion += 1
    }

    /// Today itself: the tab, without the pushed Supplements and « Pourquoi » screens.
    private func showTodayRoot() {
        selectedTab = .today
        isShowingSupplements = false
        todayRootVersion += 1
    }
}

/// A week recap request: the chosen week (its Monday), or `nil` for the week that ends when it is displayed
/// (`WeekReviewCalendar.endingWeek`). Each request is new: the same week requested again reopens the sheet.
struct WeekReviewRequest: Identifiable, Equatable {
    let id = UUID()
    let weekStart: Date?
}
