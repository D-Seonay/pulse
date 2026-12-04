import Foundation
import PulseDomain

extension TrainEnvironment {
    /// `date` écrite dans la langue de l'app (`PulseLocale`), dans le calendrier de l'environnement, avec les champs que `fields`
    /// ajoute au style.
    func text(of date: Date, fields: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current, calendar: calendar,
                                     timeZone: calendar.timeZone)
        return date.formatted(fields(style))
    }
}
