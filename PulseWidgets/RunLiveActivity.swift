import ActivityKit
import PulseDesignSystem
import PulseLiveActivity
import SwiftUI
import WidgetKit

/// The run Live Activity: time, filtered GPS distance, average pace and, for a guided interval run, the current block
/// on the Lock Screen and in the Dynamic Island, with Pause and Resume. It shows nothing but
/// `ContentState`, never heart rate. When stale (no update for two minutes), it says it was interrupted.
struct RunLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PulseRunAttributes.self) { context in
            RunLockScreenView(state: context.model)
                .activityBackgroundTint(PulsePalette.liveBackground)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RunIslandLeading()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RunIslandTrailing(state: context.model)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RunIslandBottom(state: context.model)
                }
            } compactLeading: {
                Image(systemName: "figure.run")
                    .foregroundStyle(RunActivityStyle.accent)
                    .accessibilityHidden(true)
            } compactTrailing: {
                RunCompactTime(state: context.model)
            } minimal: {
                RunMinimalView(state: context.model)
            }
            .keylineTint(RunActivityStyle.accent)
        }
    }
}

extension ActivityViewContext<PulseRunAttributes> {
    fileprivate var model: RunActivityModel {
        RunActivityModel(sessionID: attributes.sessionID, content: state, isStale: isStale)
    }
}

#if DEBUG
extension PulseRunAttributes {
    fileprivate static let preview = PulseRunAttributes(sessionID: UUID(uuidString: "00000000-0000-0000-0000-000000000002") ?? UUID())
}

extension PulseRunAttributes.ContentState {
    fileprivate static var running: Self {
        Self(title: "Sortie facile", timerStart: .now.addingTimeInterval(-1_450), frozenElapsedSeconds: 1_450, distanceMeters: 4_380,
             averagePaceSecondsPerKm: 332)
    }

    fileprivate static var intervals: Self {
        Self(title: "Fractionné", timerStart: .now.addingTimeInterval(-1_450), distanceMeters: 4_380, averagePaceSecondsPerKm: 332,
             intervalKind: "recovery", intervalRepetition: 3, intervalRepetitions: 8, intervalSeconds: 90,
             intervalEndsAt: .now.addingTimeInterval(72))
    }

    fileprivate static var paused: Self {
        Self(title: "Sortie facile", frozenElapsedSeconds: 1_450, distanceMeters: 4_380, averagePaceSecondsPerKm: 332, isPaused: true)
    }
}

#Preview("Lock Screen, accessibility 3") {
    RunLockScreenView(state: RunActivityModel(sessionID: UUID(), content: .paused))
        .background(PulsePalette.liveBackground)
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Lock Screen, interrupted") {
    RunLockScreenView(state: RunActivityModel(sessionID: UUID(), content: .running, isStale: true))
        .background(PulsePalette.liveBackground)
}

#Preview("Lock Screen", as: .content, using: PulseRunAttributes.preview) {
    RunLiveActivity()
} contentStates: {
    PulseRunAttributes.ContentState.running
    PulseRunAttributes.ContentState.intervals
    PulseRunAttributes.ContentState.paused
}

#Preview("Compact", as: .dynamicIsland(.compact), using: PulseRunAttributes.preview) {
    RunLiveActivity()
} contentStates: {
    PulseRunAttributes.ContentState.running
    PulseRunAttributes.ContentState.paused
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: PulseRunAttributes.preview) {
    RunLiveActivity()
} contentStates: {
    PulseRunAttributes.ContentState.running
    PulseRunAttributes.ContentState.paused
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: PulseRunAttributes.preview) {
    RunLiveActivity()
} contentStates: {
    PulseRunAttributes.ContentState.running
    PulseRunAttributes.ContentState.paused
}
#endif
