import Foundation
import PulseDomain

extension Weekday {
    /// The weekday of `date` in `calendar`.
    public init(date: Date, calendar: Calendar) {
        // `Calendar.component(.weekday, …)`: Sunday = 1, Monday = 2, ... Saturday = 7.
        let index = (calendar.component(.weekday, from: date) + 5) % 7
        self = Self.allCases[index]
    }

    /// Position in the week, Monday = 0.
    public var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}
