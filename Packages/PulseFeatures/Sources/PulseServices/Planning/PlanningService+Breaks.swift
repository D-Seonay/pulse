import Foundation
import PulseDomain

extension PlanningService {
    /// Saves `pause`, new or changed, on the profile: the days it covers stop being missed, and the other breaks it overlaps
    /// are trimmed around it (`UserProfile.setTrainingBreak`). The last day never comes before the first, and the break never
    /// lasts more than `UserProfile.maximumBreakDays` days.
    public func setBreak(_ pause: TrainingBreak) async throws {
        try await writes.run {
            guard var profile = try await self.profiles.load() else { throw PlanningError.noProfile }
            var stored = pause
            let first = self.calendar.startOfDay(for: pause.firstDay)
            let longest = self.calendar.date(byAdding: .day, value: UserProfile.maximumBreakDays - 1, to: first) ?? first
            stored.lastDay = min(max(self.calendar.startOfDay(for: pause.lastDay), first), longest)
            stored.firstDay = first
            profile.setTrainingBreak(stored, calendar: self.calendar)
            profile.updatedAt = self.now()
            try await self.profiles.save(profile)
        }
    }

    /// Ends the break `id` today: its past days stay paused, today and the days after are planned again. A break that had not
    /// started yet is removed.
    public func endBreak(_ id: UUID) async throws {
        try await writes.run {
            guard var profile = try await self.profiles.load() else { throw PlanningError.noProfile }
            profile.endTrainingBreak(id, now: self.now(), calendar: self.calendar)
            profile.updatedAt = self.now()
            try await self.profiles.save(profile)
        }
    }
}
