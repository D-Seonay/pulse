import Foundation
import PulseDomain

/// Dates and times written in the app language (#95). In French, the usual formats, to the byte; in another language,
/// the localized template of the region (« Nov 24 », « 11:10 PM »).
public enum PulseDateText {
    /// « 23:10 » in French; the time of the region elsewhere (« 11:10 PM » in the United States, « 23:10 » in the United Kingdom).
    public static func time(_ date: Date, calendar: Calendar, locale: Locale = PulseLocale.current) -> String {
        formatted(date, calendar: calendar, french: "HH:mm", template: "jmm", locale: locale)
    }

    /// `date` in the exact French format (`french`) when the app is in French, in the localized template (`template`) otherwise.
    public static func formatted(_ date: Date, calendar: Calendar, french: String, template: String,
                                 locale: Locale = PulseLocale.current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        if PulseLocale.isFrench(locale) {
            formatter.dateFormat = french
        } else {
            formatter.setLocalizedDateFormatFromTemplate(template)
        }
        return formatter.string(from: date)
    }
}
