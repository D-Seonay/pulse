import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The texts of the mixed-day screens. The spoken announcements and the Live Activity detail are `MixedText`
/// (PulseServices); targets stay metric, like the Hyrox race.
public enum MixedScreenText {
    static let minus = "\u{2212}"

    // MARK: Times

    /// 754 → « 12:34 », 3_723 → « 1:02:03 »: a stopwatch, whole seconds dropped.
    static func clock(seconds: Double) -> String {
        clock(wholeSeconds: Int(max(0, seconds).rounded(.down)))
    }

    /// A saved time, rounded to the nearest second (half away from zero).
    static func roundedClock(seconds: Double) -> String {
        clock(wholeSeconds: Int(max(0, seconds).rounded()))
    }

    /// « 12 minutes 34 ».
    static func spokenClock(seconds: Double) -> String {
        PulseSpoken.duration(seconds: Int(max(0, seconds).rounded(.down)))
    }

    /// « 4 minutes 50 »: a saved time, rounded like `roundedClock`.
    static func roundedSpokenClock(seconds: Double) -> String {
        PulseSpoken.duration(seconds: Int(max(0, seconds).rounded()))
    }

    /// 754 → « 12:34 », 3_723 → « 1:02:03 »; the app's resume bar uses it too.
    public static func clock(wholeSeconds total: Int) -> String {
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        let padded = seconds < 10 ? "0\(seconds)" : "\(seconds)"
        guard hours > 0 else { return "\(minutes):\(padded)" }
        return "\(hours):\(minutes < 10 ? "0" : "")\(minutes):\(padded)"
    }

    // MARK: Differences

    /// « −0:12 » (faster), « +0:08 » (slower), « 0:00 »; rounded to the second, half away from zero. `nil` gives no text.
    static func delta(_ seconds: Double?) -> String? {
        guard let rounded = seconds.map({ Int($0.rounded()) }) else { return nil }
        let sign = rounded < 0 ? minus : rounded > 0 ? "+" : ""
        return sign + clock(wholeSeconds: abs(rounded))
    }

    /// « 12 secondes plus rapide », « 1 minute 5 plus lent », « Même temps ».
    static func deltaSpoken(_ seconds: Double?) -> String? {
        guard let rounded = seconds.map({ Int($0.rounded()) }) else { return nil }
        guard rounded != 0 else { return String(localized: "Même temps", bundle: .module) }
        let amount = PulseSpoken.duration(seconds: abs(rounded))
        return rounded < 0 ? String(localized: "\(amount) plus rapide", bundle: .module)
            : String(localized: "\(amount) plus lent", bundle: .module)
    }

    // MARK: Running screen

    /// « Étape suivante », or « Terminer » on the last step.
    static func advanceTitle(isLast: Bool) -> String {
        isLast ? String(localized: "Terminer", bundle: .module) : String(localized: "Étape suivante", bundle: .module)
    }

    /// « Tour 3/8 ».
    static func roundProgress(round: Int, of rounds: Int) -> String {
        String(localized: "Tour \(round)/\(rounds)", bundle: .module)
    }

    /// « Étape 3/8 »: a single-round circuit counts its steps instead.
    static func stepProgress(step: Int, of steps: Int) -> String {
        String(localized: "Étape \(step)/\(steps)", bundle: .module)
    }

    /// « Ensuite : SkiErg · 1000 m ».
    static func next(name: String, detail: String) -> String {
        String(localized: "Ensuite : \(name) · \(detail)", bundle: .module)
    }

    static var lastStep: String {
        String(localized: "Dernière étape", bundle: .module)
    }

    // MARK: Start screen

    /// « 8 km de course », « 800 m de course ».
    static func runDistance(meters: Double) -> String {
        let distance = meters >= 1_000
            ? "\((meters / 1_000).formatted(.number.locale(PulseLocale.current).precision(.fractionLength(0...1)))) km"
            : "\(Int(meters.rounded())) m"
        return String(localized: "\(distance) de course", bundle: .module)
    }

    // MARK: Recap

    /// « Temps total »; for a stopped session, the total only counts the completed steps and says so.
    static func totalTitle(isStopped: Bool) -> String {
        isStopped ? String(localized: "Temps des étapes faites", bundle: .module) : String(localized: "Temps total", bundle: .module)
    }

    static func recapHeader(isStopped: Bool?) -> String {
        switch isStopped {
        case true?: String(localized: "Séance arrêtée", bundle: .module)
        case false?: String(localized: "Séance terminée", bundle: .module)
        case nil: String(localized: "Séance enregistrée", bundle: .module)
        }
    }

    // MARK: Errors

    static var strengthSessionActive: String {
        String(localized: "Une séance de musculation est en cours.", bundle: .module)
    }

    static var runActive: String {
        String(localized: "Une course est en cours.", bundle: .module)
    }

    static var interruptedWaiting: String {
        String(localized: "Une séance Hyrox interrompue attend : enregistre-la ou supprime-la d'abord.", bundle: .module)
    }

    static var alreadyRunning: String {
        String(localized: "Une séance Hyrox est déjà en cours.", bundle: .module)
    }

    static var startFailed: String {
        String(localized: "Pulse n'a pas pu démarrer la séance.", bundle: .module)
    }

    static var interruptedNotSaved: String {
        String(localized: "Pulse n'a pas pu enregistrer la séance interrompue.", bundle: .module)
    }
}
