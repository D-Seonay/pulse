import Foundation
import PulseDomain

extension TrainEnvironment {
    /// `date` written in the language of the app (`PulseLocale`), in the calendar of the environment, with the fields that `fields`
    /// adds to the style.
    func text(of date: Date, fields: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current, calendar: calendar,
                                     timeZone: calendar.timeZone)
        return date.formatted(fields(style))
    }
}
