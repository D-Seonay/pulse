import ActivityKit
import Foundation
import PulseDomain
import PulseLiveActivity
import WidgetFeature

/// The run's Live Activity on top of ActivityKit. It keeps nothing: the activities in progress are reread from `Activity.activities`,
/// which survives a force quit of the app. A system refusal (Live Activities disabled) leaves the run without an activity.
struct RunActivityController: RunActivityControlling {
    func start(_ state: RunActivityState) async {
        do {
            _ = try Activity.request(attributes: Self.attributes(for: state), content: Self.content(for: state))
        } catch {
            logger.failure("Live Activity de la course refusée", error)
        }
    }

    /// Updates the run's activity; without one (closed by the user or the system), nothing.
    func update(_ state: RunActivityState) async {
        let content = Self.content(for: state)
        for activity in Activity<PulseRunAttributes>.activities where activity.attributes.sessionID == state.sessionID {
            await activity.update(content)
        }
    }

    /// There is only one run in progress: ending its activity means ending them all.
    func end() async {
        await endAll()
    }

    func endAll() async {
        for activity in Activity<PulseRunAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func attributes(for state: RunActivityState) -> PulseRunAttributes {
        PulseRunAttributes(sessionID: state.sessionID)
    }

    /// The current block is passed flat through `RunActivityIntervalFields`, which the widget rereads the same way.
    static func contentState(for state: RunActivityState) -> PulseRunAttributes.ContentState {
        let interval = RunActivityIntervalFields(state.interval)
        return PulseRunAttributes.ContentState(
            title: state.title, timerStart: state.timerStart, frozenElapsedSeconds: state.frozenElapsedSeconds,
            distanceMeters: state.distanceMeters, averagePaceSecondsPerKm: state.averagePaceSecondsPerKm, isPaused: state.isPaused,
            intervalKind: interval.kind, intervalRepetition: interval.repetition, intervalRepetitions: interval.repetitions,
            intervalSeconds: interval.seconds, intervalMeters: interval.meters, intervalEndsAt: interval.endsAt)
    }

    /// The staleness comes from the state: each update pushes it back, and with no update (app force-quit) the widget shows the
    /// activity as « interrompue » instead of a timer still running.
    static func content(for state: RunActivityState) -> ActivityContent<PulseRunAttributes.ContentState> {
        ActivityContent(state: contentState(for: state), staleDate: state.staleDate)
    }
}
