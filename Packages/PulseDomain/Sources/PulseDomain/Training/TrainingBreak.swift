import Foundation

/// Why the user is taking a break from training. Only `illness` changes what comes after: the first sessions back are lighter.
public enum TrainingBreakReason: String, Sendable, Codable, CaseIterable {
    case vacation
    case illness
    case personal
}

/// A break from training chosen by the user (holidays, illness, personal reasons): the planned days it covers are neither
/// missed nor offered for catch-up, and the weeks it touches never break the streak.
///
/// Days are civil days at midnight in the calendar that wrote them, both ends included.
public struct TrainingBreak: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var reason: TrainingBreakReason
    /// The first day of the break, at midnight.
    public var firstDay: Date
    /// The last day of the break, at midnight, included.
    public var lastDay: Date
    public var createdAt: Date

    public init(id: UUID = UUID(), reason: TrainingBreakReason, firstDay: Date, lastDay: Date, createdAt: Date) {
        self.id = id
        self.reason = reason
        self.firstDay = firstDay
        self.lastDay = lastDay
        self.createdAt = createdAt
    }

    /// True when `date` falls on one of the break's days.
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        let day = calendar.startOfDay(for: date)
        return calendar.startOfDay(for: firstDay) <= day && day <= calendar.startOfDay(for: lastDay)
    }

    /// The day after the last day, at midnight: training resumes then.
    public func resumeDay(calendar: Calendar) -> Date {
        let last = calendar.startOfDay(for: lastDay)
        return calendar.date(byAdding: .day, value: 1, to: last) ?? last
    }

    /// True when the break covers at least one day of the 7-day week starting on `weekStart`.
    public func overlapsWeek(startingOn weekStart: Date, calendar: Calendar) -> Bool {
        let start = calendar.startOfDay(for: weekStart)
        guard let end = calendar.date(byAdding: .day, value: 6, to: start) else { return false }
        return calendar.startOfDay(for: firstDay) <= end && start <= calendar.startOfDay(for: lastDay)
    }
}

extension Array where Element == TrainingBreak {
    /// The break covering `date`, the most recently created one if several do.
    public func covering(_ date: Date, calendar: Calendar) -> TrainingBreak? {
        filter { $0.contains(date, calendar: calendar) }.max { $0.createdAt < $1.createdAt }
    }

    /// True when a break covers at least one day of the week starting on `weekStart`.
    public func touchWeek(startingOn weekStart: Date, calendar: Calendar) -> Bool {
        contains { $0.overlapsWeek(startingOn: weekStart, calendar: calendar) }
    }

    /// The break running today or starting later, the earliest first: the one the app shows and lets the user end or change.
    public func current(now: Date, calendar: Calendar) -> TrainingBreak? {
        let today = calendar.startOfDay(for: now)
        return filter { calendar.startOfDay(for: $0.lastDay) >= today }.min { $0.firstDay < $1.firstDay }
    }
}

extension UserProfile {
    /// The longest break the app lets the user set, in days.
    public static let maximumBreakDays = 92

    /// Adds `newBreak`, replacing any break with the same id; the other breaks it overlaps are trimmed around it or removed,
    /// so a day is never covered twice.
    public mutating func setTrainingBreak(_ newBreak: TrainingBreak, calendar: Calendar) {
        let first = calendar.startOfDay(for: newBreak.firstDay)
        let last = calendar.startOfDay(for: newBreak.lastDay)
        var kept: [TrainingBreak] = []
        for existing in trainingBreaks where existing.id != newBreak.id {
            let start = calendar.startOfDay(for: existing.firstDay)
            let end = calendar.startOfDay(for: existing.lastDay)
            guard start <= last, first <= end else {
                kept.append(existing)
                continue
            }
            if start < first, let dayBefore = calendar.date(byAdding: .day, value: -1, to: first) {
                var before = existing
                before.lastDay = dayBefore
                kept.append(before)
            }
            if end > last, let dayAfter = calendar.date(byAdding: .day, value: 1, to: last) {
                var after = existing
                after.id = start < first ? UUID() : existing.id
                after.firstDay = dayAfter
                kept.append(after)
            }
        }
        var stored = newBreak
        stored.firstDay = first
        stored.lastDay = last
        kept.append(stored)
        trainingBreaks = kept.sorted { $0.firstDay < $1.firstDay }
    }

    /// Ends the break `id` before today: it keeps its past days and stops yesterday; a break that had not started yet, or that
    /// started today, is removed.
    public mutating func endTrainingBreak(_ id: UUID, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        trainingBreaks = trainingBreaks.compactMap { existing in
            guard existing.id == id else { return existing }
            guard calendar.startOfDay(for: existing.firstDay) < today,
                  let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return nil }
            var ended = existing
            ended.lastDay = min(calendar.startOfDay(for: existing.lastDay), yesterday)
            return ended
        }
    }
}
