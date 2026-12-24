import Foundation

/// The moments when the widget changes appearance without the app having reloaded it.
public enum RecoveryWidgetTimeline {
    /// Now, then the start of the next day: yesterday's score is not today's.
    /// The extension then asks for a new timeline (`.atEnd`).
    public static func entryDates(now: Date, calendar: Calendar) -> [Date] {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return [now] }
        return [now, tomorrow]
    }
}
