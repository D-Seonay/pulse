import Foundation
import PulseDesignSystem
import PulseDomain

/// The line of the « Pourquoi » screen that gives the target pace of today's run and where it comes from:
/// « Allure cible 6:10–6:40 /km », « D'après ton 5 km en 24:30 du 12 nov. ». A pure function.
enum WhyRunPace {
    /// The target line; with moderate fatigue, the detail also says the shift of 10 s/km.
    static func change(_ target: RunPaceTarget, calendar: Calendar) -> WhyContent.Change {
        var detail = source(target.source, calendar: calendar, spoken: false)
        var spoken = source(target.source, calendar: calendar, spoken: true)
        if target.isEased {
            let eased = String(localized: "Fatigue modérée : \(RunPaceTarget.fatigueShift) s/km plus lente que d'habitude.",
                               bundle: .module)
            detail += " " + eased
            spoken += " " + eased
        }
        return WhyContent.Change(pill: "\u{2248}", title: SessionCardState.paceText(target), detail: detail, spokenDetail: spoken,
                                 spokenTitle: SessionCardState.paceText(target, spoken: true))
    }

    /// « D'après ton 5 km en 24:30 du 12 nov. », « D'après ta sortie de 7,2 km en 41:10 du 3 déc. »; `spoken`: the time and the
    /// date spelled out (« 24 minutes 30 », « 12 novembre »).
    static func source(_ effort: RunPaceEffort, calendar: Calendar, spoken: Bool) -> String {
        let seconds = Int(effort.seconds.rounded())
        let time = spoken ? PulseSpoken.duration(seconds: seconds) : clock(seconds)
        let date = spoken ? PulseSpoken.date(effort.date, calendar: calendar) : shortDate(effort.date, calendar: calendar)
        let sentence: String = switch effort.meters {
        case 4_999...5_001:
            String(localized: "D'après ton 5 km en \(time) du \(date)", bundle: .module)
        case 9_999...10_001:
            String(localized: "D'après ton 10 km en \(time) du \(date)", bundle: .module)
        case 21_096...21_099:
            String(localized: "D'après ton semi-marathon en \(time) du \(date)", bundle: .module)
        default:
            String(localized: "D'après ta sortie de \(distanceText(effort.meters, spoken: spoken)) en \(time) du \(date)",
                   bundle: .module)
        }
        // « 12 nov. » already ends with a period: the sentence does not take a second one.
        return sentence.hasSuffix(".") ? sentence : sentence + "."
    }

    /// « 7,2 km », or « 7,2 kilomètres » when spoken; in miles in a region that uses miles.
    private static func distanceText(_ meters: Double, spoken: Bool) -> String {
        spoken ? PulseSpoken.kilometres(meters / 1_000) : PulseUnits.current.distance(meters: meters, maxFractionDigits: 1)
    }

    /// « 24:30 », « 1:02:05 ».
    static func clock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let (hours, minutes, rest) = (total / 3_600, total % 3_600 / 60, total % 60)
        let padded = { (value: Int) in value < 10 ? "0\(value)" : "\(value)" }
        return hours > 0 ? "\(hours):\(padded(minutes)):\(padded(rest))" : "\(minutes):\(padded(rest))"
    }

    /// « 12 nov. », « Nov 12 ».
    static func shortDate(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = PulseLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter.string(from: date)
    }
}
