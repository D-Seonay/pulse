import Foundation

/// L'heure d'un réglage écrite à partir des minutes depuis minuit (#268) : heure d'une prise, coucher conseillé, rappel. En
/// français, sur 24 h comme les textes du catalogue (« 22:45 ») ; ailleurs, l'horloge de la région (« 10:45 PM » aux États-Unis,
/// « 22:45 » au Royaume-Uni). Une heure tirée d'une `Date` passe par `PulseDateText.time`, qui suit la même règle.
public enum PulseClock {
    private static let dayMinutes = 24 * 60

    /// « 22:45 », « 08:00 » en français (« 8:00 » sans `padsFrenchHour`) ; « 10:45 PM », « 8:00 AM » aux États-Unis. Les minutes
    /// hors d'une journée y reviennent : -5 donne « 23:55 », 1 520 « 01:20 ».
    public static func text(minutes: Int, locale: Locale = PulseLocale.current, padsFrenchHour: Bool = true) -> String {
        let day = (minutes % dayMinutes + dayMinutes) % dayMinutes
        if PulseLocale.isFrench(locale) {
            let minute = String(format: "%02d", day % 60)
            return padsFrenchHour ? String(format: "%02d:", day / 60) + minute : "\(day / 60):" + minute
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(day * 60)))
    }
}
