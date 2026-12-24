import Foundation
import PulseDomain

/// The window of a night and the filter of the intervals it keeps, shared by `NightAggregator` (the score) and
/// `NightSleepBuilder` (the Night screen) so that they never diverge.
enum NightWindow {
    /// Start of the night's candidate window, in hours before midnight of the wake-up day (18:00 the evening before).
    static let startHours = -6
    /// End of the candidate window, in hours after midnight (noon).
    static let endHours = 12

    /// The asleep intervals of the night of `day` (local midnight of the wake-up day): those whose end falls in the window, and
    /// those that extend this sleep past noon (night work: to bed at 07:00, up at 14:00). An interval that ends after noon
    /// continues the night when it starts less than `NightSleepBuilder.blockGap` after the end of the sleep already kept; with no
    /// finished sleep in the window (sleep without stages, in a single interval), when it starts in the window.
    /// It always ends before the next night's window: so it never belongs to two nights, and a nap started more than an hour
    /// after wake-up stays outside the night.
    static func retainedAsleep(for day: Date, in sleep: [SleepInterval], calendar: Calendar) -> [SleepInterval] {
        let start = hours(startHours, from: day, calendar: calendar)
        let end = hours(endHours, from: day, calendar: calendar)
        let asleep = sleep.filter { $0.stage.isAsleep && $0.end > $0.start }
        let inWindow = asleep.filter { $0.end >= start && $0.end <= end }
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        let nextStart = hours(startHours, from: nextDay, calendar: calendar)
        var reached = inWindow.map(\.end).max()
        var continued: Set<Int> = []
        for (index, interval) in asleep.enumerated().sorted(by: { $0.element.start < $1.element.start })
        where interval.end > end && interval.end < nextStart {
            if let reached {
                guard interval.start <= reached.addingTimeInterval(NightSleepBuilder.blockGap) else { break }
            } else {
                guard interval.start >= start, interval.start < end else { continue }
            }
            continued.insert(index)
            reached = max(reached ?? interval.end, interval.end)
        }
        guard !continued.isEmpty else { return inWindow }
        // The received order is kept, as before.
        return asleep.enumerated().filter { ($0.element.end >= start && $0.element.end <= end) || continued.contains($0.offset) }
            .map(\.element)
    }

    static func hours(_ hours: Int, from date: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .hour, value: hours, to: date) ?? date.addingTimeInterval(Double(hours) * 3600)
    }
}
