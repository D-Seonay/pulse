// swiftlint:disable force_unwrapping
import Foundation

/// Gregorian calendar in the Europe/Paris time zone, shared by the engine tests.
enum TestCalendar {
    static let paris: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    /// Local midnight of the given day.
    static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        date(year, month, day, 0, 0)
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        paris.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// `day` shifted by `offset` days (negative toward the past), through the calendar.
    static func shift(_ day: Date, by offset: Int) -> Date {
        paris.date(byAdding: .day, value: offset, to: day)!
    }
}
// swiftlint:enable force_unwrapping
