import Foundation
import PulseDomain

/// Les dates et les heures écrites dans la langue de l'app (#95). En français, les formats de toujours, à l'octet près ; dans
/// une autre langue, le gabarit localisé de la région (« Nov 24 », « 11:10 PM »).
public enum PulseDateText {
    /// « 23:10 » en français ; l'heure de la région ailleurs (« 11:10 PM » aux États-Unis, « 23:10 » au Royaume-Uni).
    public static func time(_ date: Date, calendar: Calendar, locale: Locale = PulseLocale.current) -> String {
        formatted(date, calendar: calendar, french: "HH:mm", template: "jmm", locale: locale)
    }

    /// `date` au format français exact (`french`) quand l'app est en français, au gabarit localisé (`template`) sinon.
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
