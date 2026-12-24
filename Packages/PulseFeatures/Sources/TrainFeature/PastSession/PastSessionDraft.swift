import Foundation

/// What « Saisir une séance passée » asks before the entry screen (spec M4 §19.4): the day, the start time, the duration
/// and the routine (or an empty session). The session must be finished at the time of entry **(constructor choice)**.
public struct PastSessionDraft: Sendable, Equatable {
    public static let durationRange = 10...240
    public static let durationStep = 5
    static let defaultMinutes = 60

    /// The day of the session; only its date counts.
    public var day: Date
    /// The start time; only its hours and minutes count.
    public var startTime: Date
    public var durationMinutes: Int
    /// The routine of the active program to reuse; `nil` for an empty session.
    public var routineID: UUID?

    public init(day: Date, startTime: Date, durationMinutes: Int, routineID: UUID? = nil) {
        self.day = day
        self.startTime = startTime
        self.durationMinutes = durationMinutes
        self.routineID = routineID
    }

    /// Today, one hour before the current full hour, for one hour: at 19:10, from 18:00 to 19:00.
    public static func initial(now: Date, calendar: Calendar) -> PastSessionDraft {
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let start = calendar.date(byAdding: .hour, value: -1, to: hour) ?? hour
        return PastSessionDraft(day: start, startTime: start, durationMinutes: defaultMinutes)
    }

    /// The start: the date of `day` at the time of `startTime`.
    public func start(calendar: Calendar) -> Date? {
        let date = calendar.dateComponents([.year, .month, .day], from: day)
        let time = calendar.dateComponents([.hour, .minute], from: startTime)
        var components = DateComponents(year: date.year, month: date.month, day: date.day, hour: time.hour, minute: time.minute)
        components.timeZone = calendar.timeZone
        return calendar.date(from: components)
    }

    /// The start and end of the session, or `nil` if it is not yet finished at `now` (`problem(now:calendar:)` says why).
    public func interval(now: Date, calendar: Calendar) -> DateInterval? {
        guard problem(now: now, calendar: calendar) == nil, let start = start(calendar: calendar) else { return nil }
        return DateInterval(start: start, duration: TimeInterval(durationMinutes * 60))
    }

    /// What prevents entering the session, or `nil`.
    public func problem(now: Date, calendar: Calendar) -> String? {
        guard let start = start(calendar: calendar) else {
            return String(localized: "Cette date n'existe pas.", bundle: .module)
        }
        if start >= now {
            return String(localized: "L'heure de début doit être passée.", bundle: .module)
        }
        if start.addingTimeInterval(TimeInterval(durationMinutes * 60)) > now {
            return String(localized: "La séance doit être finie : avance l'heure de début ou réduis la durée.", bundle: .module)
        }
        return nil
    }
}
