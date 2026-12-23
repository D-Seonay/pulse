import ActivityKit
import Foundation
import PulseDomain
import PulseLiveActivity

/// The session's Live Activity on top of ActivityKit (spec M4 §15.3). It keeps nothing: the activities in progress are reread from
/// `Activity.activities`, which survives a force quit of the app. A system refusal (Live Activities disabled) leaves the session
/// without an activity.
struct SessionActivityController: SessionActivityControlling {
    func start(_ state: SessionActivityState) async {
        do {
            _ = try Activity.request(attributes: Self.attributes(for: state), content: Self.content(for: state))
        } catch {
            logger.failure("Live Activity de la séance refusée", error)
        }
    }

    /// Updates the session's activity; without one (closed by the user or the system), nothing.
    func update(_ state: SessionActivityState) async {
        let content = Self.content(for: state)
        for activity in Activity<PulseSessionAttributes>.activities where activity.attributes.sessionID == state.sessionID {
            await activity.update(content)
        }
    }

    /// There is only one session in progress: ending its activity means ending them all.
    func end() async {
        await endAll(except: nil)
    }

    func endAll(except sessionID: UUID?) async {
        for activity in Activity<PulseSessionAttributes>.activities where activity.attributes.sessionID != sessionID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func attributes(for state: SessionActivityState) -> PulseSessionAttributes {
        PulseSessionAttributes(sessionID: state.sessionID)
    }

    static func contentState(for state: SessionActivityState) -> PulseSessionAttributes.ContentState {
        PulseSessionAttributes.ContentState(title: state.title, startedAt: state.startedAt, restStartedAt: state.restStartedAt,
                                            restEndsAt: state.restEndsAt, nextSet: state.nextSet, nextSetID: state.nextSetID,
                                            doneSets: state.doneSets, plannedSets: state.plannedSets)
    }

    private static func content(for state: SessionActivityState) -> ActivityContent<PulseSessionAttributes.ContentState> {
        // When the rest ends, the activity becomes stale: the Lock Screen goes back to non-rest without waiting for the app.
        ActivityContent(state: contentState(for: state), staleDate: state.restEndsAt)
    }
}
