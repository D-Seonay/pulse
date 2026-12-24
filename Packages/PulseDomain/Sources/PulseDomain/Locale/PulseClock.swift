import Foundation
import Synchronization

/// The time of a setting written from minutes since midnight (#268): time of an intake, recommended bedtime, reminder. In
/// French, on 24 h like the catalog texts (« 22:45 »); elsewhere, the region's clock (« 10:45 PM » in the United States,
/// « 22:45 » in the United Kingdom). A time taken from a `Date` goes through `PulseDateText.time`, which follows the same rule.
public enum PulseClock {
    private static let dayMinutes = 24 * 60
    /// One formatter per locale, kept: time lists (intakes, menus of about 48 choices) ask for many at once.
    /// Writing happens under the lock, the formatter never leaves it.
    private static let formatters = Mutex<[String: DateFormatter]>([:])

    /// « 22:45 », « 08:00 » in French (« 8:00 » without `padsFrenchHour`); « 10:45 PM », « 8:00 AM » in the United States. Minutes
    /// outside a day wrap into it: -5 gives « 23:55 », 1 520 gives « 01:20 ».
    public static func text(minutes: Int, locale: Locale = PulseLocale.current, padsFrenchHour: Bool = true) -> String {
        let day = (minutes % dayMinutes + dayMinutes) % dayMinutes
        if PulseLocale.isFrench(locale) {
            let minute = String(format: "%02d", day % 60)
            return padsFrenchHour ? String(format: "%02d:", day / 60) + minute : "\(day / 60):" + minute
        }
        let date = Date(timeIntervalSince1970: TimeInterval(day * 60))
        return formatters.withLock { cache in
            let formatter = cache[locale.identifier] ?? {
                let formatter = DateFormatter()
                formatter.locale = locale
                formatter.timeZone = .gmt
                formatter.setLocalizedDateFormatFromTemplate("jmm")
                cache[locale.identifier] = formatter
                return formatter
            }()
            return formatter.string(from: date)
        }
    }
}
