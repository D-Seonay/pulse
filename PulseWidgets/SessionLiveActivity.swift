import ActivityKit
import PulseDesignSystem
import PulseDomain
import PulseLiveActivity
import SwiftUI
import WidgetFeature
import WidgetKit

/// The session Live Activity (M4 spec §15.3): the rest and the next set on the Lock Screen and in the Dynamic Island,
/// the title and the elapsed time outside rest, and the progress of the work sets throughout. It shows nothing but
/// `ContentState` (M4 spec §15.4).
/// Tapped outside its buttons, it reopens the session in progress (`start-session`), not just the app.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PulseSessionAttributes.self) { context in
            SessionLockScreenView(state: context.model)
                .activityBackgroundTint(PulsePalette.liveBackground)
                .activitySystemActionForegroundColor(SessionActivityStyle.text)
                .widgetURL(AppLink.startSession.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SessionIslandLeading(state: context.model)
                }
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    SessionIslandTrailing(state: context.model)
                }
                DynamicIslandExpandedRegion(.center) {
                    SessionIslandCenter(state: context.model)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SessionIslandBottom(state: context.model)
                }
            } compactLeading: {
                SessionCompactLeading(state: context.model)
            } compactTrailing: {
                SessionCompactTime(state: context.model)
            } minimal: {
                SessionMinimalView(state: context.model)
            }
            .keylineTint(SessionActivityStyle.accent)
            .widgetURL(AppLink.startSession.url)
        }
    }
}

extension ActivityViewContext<PulseSessionAttributes> {
    /// The displayed state: a stale activity (rest end passed) is out of rest.
    /// The shared weight unit is read again at each update: VoiceOver says « kilos » or « livres » like the app.
    fileprivate var model: SessionActivityModel {
        WidgetUnitsStore.appGroup().apply()
        return SessionActivityModel(content: state, isStale: isStale)
    }
}

#if DEBUG
extension PulseSessionAttributes {
    fileprivate static let preview = PulseSessionAttributes(sessionID: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID())
}

extension PulseSessionAttributes.ContentState {
    fileprivate static var resting: Self {
        Self(title: "Pectoraux et triceps", startedAt: .now.addingTimeInterval(-1_500),
             restStartedAt: .now.addingTimeInterval(-8), restEndsAt: .now.addingTimeInterval(112),
             nextSet: "Développé couché à la barre · série 2 · 70 kg × 5", doneSets: 4, plannedSets: 15)
    }

    fileprivate static var working: Self {
        Self(title: "Pectoraux et triceps", startedAt: .now.addingTimeInterval(-1_500),
             nextSet: "Développé couché à la barre · série 2 · 70 kg × 5", nextSetID: UUID(), doneSets: 4, plannedSets: 15)
    }

    fileprivate static var free: Self {
        Self(title: "Séance libre", startedAt: .now.addingTimeInterval(-300))
    }
}

#Preview("Lock Screen, accessibility 3") {
    SessionLockScreenView(state: SessionActivityModel(content: .resting, isStale: false))
        .background(PulsePalette.liveBackground)
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Lock Screen outside rest, accessibility 3") {
    SessionLockScreenView(state: SessionActivityModel(content: .working, isStale: false))
        .background(PulsePalette.liveBackground)
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Lock Screen, system light appearance") {
    SessionLockScreenView(state: SessionActivityModel(content: .resting, isStale: false))
        .background(PulsePalette.liveBackground)
        .environment(\.colorScheme, .light)
}

#Preview("Lock Screen", as: .content, using: PulseSessionAttributes.preview) {
    SessionLiveActivity()
} contentStates: {
    PulseSessionAttributes.ContentState.resting
    PulseSessionAttributes.ContentState.working
    PulseSessionAttributes.ContentState.free
}

#Preview("Compact", as: .dynamicIsland(.compact), using: PulseSessionAttributes.preview) {
    SessionLiveActivity()
} contentStates: {
    PulseSessionAttributes.ContentState.resting
    PulseSessionAttributes.ContentState.working
    PulseSessionAttributes.ContentState.free
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: PulseSessionAttributes.preview) {
    SessionLiveActivity()
} contentStates: {
    PulseSessionAttributes.ContentState.resting
    PulseSessionAttributes.ContentState.working
    PulseSessionAttributes.ContentState.free
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: PulseSessionAttributes.preview) {
    SessionLiveActivity()
} contentStates: {
    PulseSessionAttributes.ContentState.resting
    PulseSessionAttributes.ContentState.working
    PulseSessionAttributes.ContentState.free
}
#endif
