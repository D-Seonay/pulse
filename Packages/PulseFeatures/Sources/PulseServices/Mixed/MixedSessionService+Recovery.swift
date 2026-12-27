import Foundation
import PulseDomain

extension MixedSessionService {
    /// On launch and when returning to the foreground: the draft of a mixed day that this process is not driving. A draft
    /// whose session is already saved is cleared and not offered.
    public func recoveryOffer() async -> MixedDraft? {
        guard active == nil, !isTransitioning, let draft = try? await drafts.load() else { return nil }
        guard await !clearIfAlreadySaved(draft) else { return nil }
        return draft
    }

    /// Resumes the draft's session when its HealthKit workout is still running: same step, same times, the keep-alive task
    /// and the Live Activity (found again by the system) restart. False without a draft or a live workout: the session can
    /// then only be saved or discarded.
    public func reattach() async -> Bool {
        if active != nil { return true }
        guard !isTransitioning else { return false }
        isTransitioning = true
        defer { isTransitioning = false }
        guard let draft = try? await drafts.load(), await recorder.recoverActiveSession() else { return false }
        let date = now()
        let session = ActiveMixed(draft: draft, recordsHealth: true, at: date)
        active = session
        consume(heartRates: nil)
        await activity.update(activityState(of: session, at: date))
        publish()
        return true
    }

    /// Saves the completed steps of the draft's session, interrupted with no live HealthKit workout: it ends at the draft's
    /// last write. The workout is written to Health, unless a finish whose save failed already did.
    public func saveInterrupted() async {
        guard !isTransitioning else { return }
        isTransitioning = true
        defer { isTransitioning = false }
        let stored: MixedDraft
        if let session = active {
            active = nil
            stopConsuming()
            if session.recordsHealth { await recorder.discard() }
            stored = session.draft
        } else {
            guard let loaded = try? await drafts.load(), await !clearIfAlreadySaved(loaded) else { return }
            // A HealthKit session attached to the launch, with no session to drive it, ends before the workout is written.
            await recorder.discard()
            stored = loaded
        }
        // The interrupted process's Live Activity may still be displayed.
        await activity.endAll()
        guard !stored.stepEnds.isEmpty else {
            try? await drafts.clear()
            endSnapshots()
            return
        }
        let end = max(stored.updatedAt, stored.startedAt)
        var draft = stored
        draft.pauses = RunSessionService.pauses(stored.pauses, closedAt: end)
        if draft.healthWrite == .none, await recorder.writeAccess() == .authorized {
            let entry = healthEntry(draft, end: end)
            draft.healthWrite = await healthWrite { try await self.recorder.save(entry) }
            // Kept before saving the session, as at the finish: a new attempt does not write the workout again.
            if draft.healthWrite != .none {
                var kept = stored
                kept.healthWrite = draft.healthWrite
                try? await drafts.save(kept)
            }
        }
        await persist(draft, end: end)
    }

    /// Drops the session in progress or the draft of an interrupted one: nothing is saved.
    public func discardInterrupted() async {
        guard !isTransitioning else { return }
        if let session = active {
            active = nil
            await drop(session)
            return
        }
        isTransitioning = true
        defer { isTransitioning = false }
        await recorder.discard()
        await activity.endAll()
        try? await drafts.clear()
        endSnapshots()
    }

    /// A draft whose session is already saved (came back after the fact) is cleared, and a HealthKit workout attached for it
    /// is ended. Called with no session in progress.
    private func clearIfAlreadySaved(_ draft: MixedDraft) async -> Bool {
        guard (try? await workouts.session(id: draft.sessionID)) != nil else { return false }
        try? await drafts.clear()
        await recorder.discard()
        return true
    }
}
