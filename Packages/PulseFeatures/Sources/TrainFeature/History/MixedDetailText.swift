import Foundation
import PulseDesignSystem

/// The times of a mixed session's recap, written like the recap screen of the session itself.
enum MixedDetailText {
    private static let minus = "\u{2212}"

    /// A saved time, rounded to the second: 754 → « 12:34 », 3 723 → « 1:02:03 ».
    static func clock(seconds: Double) -> String {
        clock(wholeSeconds: Int(max(0, seconds).rounded()))
    }

    static func clock(wholeSeconds total: Int) -> String {
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        let padded = seconds < 10 ? "0\(seconds)" : "\(seconds)"
        guard hours > 0 else { return "\(minutes):\(padded)" }
        return "\(hours):\(minutes < 10 ? "0" : "")\(minutes):\(padded)"
    }

    static func spokenClock(seconds: Double) -> String {
        PulseSpoken.duration(seconds: Int(max(0, seconds).rounded()))
    }

    /// « −0:12 » (faster), « +0:08 » (slower), « 0:00 »; rounded to the second. `nil` gives no text.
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
}
