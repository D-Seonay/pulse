import Foundation
import PulseDomain
import PulseServices

/// « Noter une activité »: the form draft, the picker order and saving the activity.
extension TrainModel {
    /// How far back the picker looks for the activities done lately.
    static let recentActivityDays = 365

    func initialActivityDraft() -> ActivityDraft {
        ActivityDraft.initial(now: environment.now(), calendar: environment.calendar)
    }

    /// What prevents saving the activity, or `nil`.
    func activityProblem(_ draft: ActivityDraft) -> String? {
        draft.problem(now: environment.now(), calendar: environment.calendar)
    }

    /// The sports of the picker, those done over the last year first; the catalog order if the history cannot be read.
    func activityPickerOrder() async -> [ActivityType] {
        let now = environment.now()
        let start = environment.calendar.date(byAdding: .day, value: -Self.recentActivityDays, to: now) ?? now
        let sessions = (try? await environment.workouts.sessionHeaders(from: start, to: now)) ?? []
        return ActivityType.pickerOrder(recent: sessions)
    }

    /// Saves the activity, writes it to Apple Health when allowed, and lets the other tabs reread: it counts in the load from
    /// now on. Returns the saved session; throws if it could not be saved (the Apple Health write never fails the save).
    @discardableResult
    public func logActivity(_ draft: ActivityDraft) async throws -> WorkoutSession? {
        guard let session = draft.session(now: environment.now(), calendar: environment.calendar) else { return nil }
        try await environment.workouts.save(session)
        defer { environment.onDataChanged() }
        if let type = session.activityType { environment.activeSession.reportActivityLogged(type) }
        if let health = environment.activeSession.health {
            return await health.export(session)
        }
        return session
    }
}
