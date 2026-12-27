import ActivityKit
import Foundation
import PulseLiveActivity
import PulseServices

/// The mixed day's Live Activity on top of ActivityKit. It keeps nothing: the activities in progress are reread from
/// `Activity.activities`, which survives a force quit of the app. A system refusal (Live Activities disabled) leaves the
/// session without an activity.
struct MixedActivityController: MixedActivityControlling {
    func start(_ state: MixedActivityState) async {
        do {
            _ = try Activity.request(attributes: Self.attributes(for: state), content: Self.content(for: state))
        } catch {
            logger.failure("Mixed Live Activity refused", error)
        }
    }

    /// Updates the session's activity; without one (closed by the user or the system), nothing.
    func update(_ state: MixedActivityState) async {
        let content = Self.content(for: state)
        for activity in Activity<PulseMixedAttributes>.activities where activity.attributes.sessionID == state.sessionID {
            await activity.update(content)
        }
    }

    /// There is only one mixed session in progress: ending its activity means ending them all.
    func end() async {
        await endAll()
    }

    func endAll() async {
        for activity in Activity<PulseMixedAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// The last state stays on the Lock Screen, already stale: the widget shows it as interrupted, with its frozen times,
    /// until the system or the user removes it.
    func endInterrupted() async {
        for activity in Activity<PulseMixedAttributes>.activities {
            await activity.end(ActivityContent(state: activity.content.state, staleDate: .now), dismissalPolicy: .default)
        }
    }

    static func attributes(for state: MixedActivityState) -> PulseMixedAttributes {
        PulseMixedAttributes(sessionID: state.sessionID)
    }

    static func contentState(for state: MixedActivityState) -> PulseMixedAttributes.ContentState {
        PulseMixedAttributes.ContentState(
            title: state.title, stepTitle: state.stepTitle, stepDetail: state.stepDetail, stepNumber: state.stepNumber,
            stepCount: state.stepCount, nextTitle: state.nextTitle, totalTimerStart: state.totalTimerStart,
            stepTimerStart: state.stepTimerStart, frozenTotalSeconds: state.frozenTotalSeconds,
            frozenStepSeconds: state.frozenStepSeconds, isPaused: state.isPaused, isFinished: state.isFinished)
    }

    /// The staleness comes from the state: each update pushes it back, and with no update (app force-quit) the widget shows the
    /// activity as « interrompue » instead of timers still running.
    static func content(for state: MixedActivityState) -> ActivityContent<PulseMixedAttributes.ContentState> {
        ActivityContent(state: contentState(for: state), staleDate: state.staleDate)
    }
}
