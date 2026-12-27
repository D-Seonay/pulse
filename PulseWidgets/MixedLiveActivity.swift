import ActivityKit
import PulseDesignSystem
import PulseLiveActivity
import SwiftUI
import WidgetKit

/// The mixed-day Live Activity (run → station → run…): current step, step timer, total and next step on the Lock Screen and in
/// the Dynamic Island, with « Étape suivante » and Pause or Resume so the phone can stay locked in a pocket. It shows nothing but
/// `ContentState`, never heart rate. When stale (no update for two minutes), it says it was interrupted.
struct MixedLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PulseMixedAttributes.self) { context in
            MixedLockScreenView(state: context.model)
                .activityBackgroundTint(PulsePalette.liveBackground)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MixedIslandLeading(state: context.model)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    MixedIslandTrailing(state: context.model)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    MixedIslandBottom(state: context.model)
                }
            } compactLeading: {
                Image(systemName: "figure.run")
                    .foregroundStyle(RunActivityStyle.accent)
                    .accessibilityHidden(true)
            } compactTrailing: {
                MixedCompactTime(state: context.model)
            } minimal: {
                MixedMinimalView(state: context.model)
            }
            .keylineTint(RunActivityStyle.accent)
        }
    }
}

extension ActivityViewContext<PulseMixedAttributes> {
    fileprivate var model: MixedActivityModel {
        MixedActivityModel(content: state, isStale: isStale)
    }
}

#if DEBUG
extension PulseMixedAttributes {
    fileprivate static let preview = PulseMixedAttributes(sessionID: UUID(uuidString: "00000000-0000-0000-0000-000000000003") ?? UUID())
}

extension PulseMixedAttributes.ContentState {
    fileprivate static var running: Self {
        Self(title: "Hyrox", stepTitle: "Course", stepDetail: "1 km", stepNumber: 3, stepCount: 16, nextTitle: "SkiErg",
             totalTimerStart: .now.addingTimeInterval(-1_260), stepTimerStart: .now.addingTimeInterval(-95))
    }

    fileprivate static var lastStep: Self {
        Self(title: "Hyrox", stepTitle: "Wall Balls", stepDetail: "100 reps", stepNumber: 16, stepCount: 16,
             totalTimerStart: .now.addingTimeInterval(-4_100), stepTimerStart: .now.addingTimeInterval(-40))
    }

    fileprivate static var finished: Self {
        Self(title: "Hyrox", stepTitle: "Wall Balls", stepDetail: "100 reps", stepNumber: 16, stepCount: 16,
             frozenTotalSeconds: 4_140, frozenStepSeconds: 240, isFinished: true)
    }

    fileprivate static var paused: Self {
        Self(title: "Hyrox", stepTitle: "Course", stepDetail: "1 km", stepNumber: 3, stepCount: 16, nextTitle: "SkiErg",
             frozenTotalSeconds: 1_260, frozenStepSeconds: 95, isPaused: true)
    }
}

#Preview("Lock Screen", as: .content, using: PulseMixedAttributes.preview) {
    MixedLiveActivity()
} contentStates: {
    PulseMixedAttributes.ContentState.running
    PulseMixedAttributes.ContentState.lastStep
    PulseMixedAttributes.ContentState.finished
    PulseMixedAttributes.ContentState.paused
}

#Preview("Compact", as: .dynamicIsland(.compact), using: PulseMixedAttributes.preview) {
    MixedLiveActivity()
} contentStates: {
    PulseMixedAttributes.ContentState.running
    PulseMixedAttributes.ContentState.paused
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: PulseMixedAttributes.preview) {
    MixedLiveActivity()
} contentStates: {
    PulseMixedAttributes.ContentState.running
    PulseMixedAttributes.ContentState.paused
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: PulseMixedAttributes.preview) {
    MixedLiveActivity()
} contentStates: {
    PulseMixedAttributes.ContentState.running
    PulseMixedAttributes.ContentState.paused
}
#endif
