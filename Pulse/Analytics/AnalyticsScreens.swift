import PulseServices
import SwiftUI

/// The screen views of the tabs and of what opens over them (docs/analytics.md): the selected tab, the live session, the run
/// and the week review.
struct AnalyticsScreens: ViewModifier {
    let analytics: any AnalyticsTracking
    let tab: MainTabView.Item
    let isLiveSessionPresented: Bool
    let isRunPresented: Bool
    let isWeekReviewPresented: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: tab, initial: true) { _, tab in analytics.track(tab.analyticsScreen) }
            .onChange(of: isLiveSessionPresented) { _, shown in if shown { analytics.track(.liveSessionScreen) } }
            .onChange(of: isRunPresented) { _, shown in if shown { analytics.track(.runScreen) } }
            .onChange(of: isWeekReviewPresented) { _, shown in if shown { analytics.track(.weekReviewScreen) } }
    }
}

extension MainTabView.Item {
    var analyticsScreen: AnalyticsEvent {
        switch self {
        case .today: .todayScreen
        case .planning: .planningScreen
        case .session: .sessionScreen
        case .stats: .statsScreen
        case .profile: .profileScreen
        }
    }
}
