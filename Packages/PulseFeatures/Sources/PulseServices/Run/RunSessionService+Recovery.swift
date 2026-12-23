import Foundation
import PulseDomain

extension RunSessionService {
    /// On launch and when returning to the foreground: the draft of a run that this process is not driving. The HealthKit workout
    /// is reattached to the run if the system kept it.
    public func recoveryOffer() async -> RunRecoveryOffer? {
        guard run == nil, !isTransitioning, let draft = try? await drafts.load() else { return nil }
        guard await !clearIfAlreadySaved(draft) else { return nil }
        let isStillRecording = await recorder.recoverActiveSession()
        let (end, builder) = Self.interruptedEnd(of: draft)
        return RunRecoveryOffer(
            sessionID: draft.sessionID, distanceMeters: draft.locationDenied ? nil : builder.distanceMeters, lastPointAt: end,
            isStillRecording: isStillRecording)
    }

    /// Resumes the draft's run when its HealthKit workout is still running: the distance is replayed, location and the Live
    /// Activity restart. Heart rate does not come back: the stream was lost with the process. A guided intervals session that
    /// entered another block while the app was dead announces it; if it stayed in the same block, it does not repeat it.
    public func reattach() async -> RunSnapshot? {
        if run != nil { return current() }
        guard !isTransitioning else { return nil }
        isTransitioning = true
        defer { isTransitioning = false }
        guard let draft = try? await drafts.load(), await recorder.recoverActiveSession() else { return nil }
        // A preview still open releases location, which the run takes over: closing it will no longer stop it.
        await stopPreview()
        let date = now()
        let builder = RunTrackBuilder.replay(startedAt: draft.startedAt, points: draft.points, pauses: draft.pauses)
        var active = ActiveRun(draft: draft, builder: builder, recordsHealth: true, at: date)
        let events = active.isPaused ? [] : active.intervalEvents(at: date)
        var points: AsyncStream<RunLocationEvent>?
        if !draft.locationDenied { points = await location.start(keepsRunningInBackground: true) }
        run = active
        consume(points: points, heartRates: nil)
        // The Live Activity survived the process: it is found again by the session identifier.
        await activity.update(activityState(of: active, at: date))
        if !active.isPaused, active.watchesForgetting {
            await reminders.scheduleForgotten(at: active.reminderReference.addingTimeInterval(Self.forgottenAfter))
        }
        publish()
        if preferences.announcesKilometres {
            for text in events.map(spokenText) where isCurrent(active.sessionID) { await announcer.announce(text) }
        }
        return current() ?? snapshot(of: active, at: date)
    }

    // MARK: Internals

    /// The end of an interrupted run, same rule as for a forgotten one: its last movement, its last resume or its start, if it
    /// comes before the last point, because points while stopped do not extend the run. With no retained point (location
    /// denied, no signal, all positions too inaccurate), GPS says nothing about movement: the run lasts until its last known
    /// activity, the last write of the draft, kept up to date over time. Also returns the run replayed with all its points.
    static func interruptedEnd(of draft: RunDraft) -> (end: Date, builder: RunTrackBuilder) {
        let builder = RunTrackBuilder.replay(startedAt: draft.startedAt, points: draft.points, pauses: draft.pauses)
        guard let last = draft.points.last?.timestamp, !builder.accepted.isEmpty else {
            return (max(draft.updatedAt, draft.startedAt), builder)
        }
        let lastResume = draft.pauses.compactMap(\.end).max() ?? draft.startedAt
        let movement = max(builder.lastMovementAt ?? draft.startedAt, lastResume, draft.startedAt)
        return (min(movement, max(last, draft.startedAt)), builder)
    }

    /// A draft whose run is already saved (came back after the fact) is cleared: nothing is offered or written a second time,
    /// and a HealthKit workout attached for it is ended. Called with no run in progress.
    func clearIfAlreadySaved(_ draft: RunDraft) async -> Bool {
        guard (try? await workouts.session(id: draft.sessionID)) != nil else { return false }
        try? await drafts.clear()
        await recorder.discard()
        return true
    }
}
