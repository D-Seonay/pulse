import Foundation
import PulseDomain

/// The texts of a mixed-day step outside the screens: the spoken announcement and the Live Activity detail. Targets stay
/// metric, like the Hyrox race: 1000 m is said and written in meters, whatever the app's distance unit.
public enum MixedText {
    /// « Course, 1 kilomètre », « SkiErg, 1000 mètres », « Wall balls, 100 répétitions », « Gainage, 60 secondes ».
    public static func spoken(name: String, step: MixedStep) -> String {
        "\(name), \(spokenTarget(step))"
    }

    /// « 1 km », « 1000 m · 102 kg », « 100 rép. · 6 kg », « 60 s ».
    public static func detail(_ step: MixedStep) -> String {
        let target = writtenTarget(step)
        guard let load = step.loadKg else { return target }
        return "\(target) · \(PulseUnits.current.weight(load, maxFractionDigits: 2))"
    }

    private static func spokenTarget(_ step: MixedStep) -> String {
        switch step.target {
        case .meters(let meters) where isOneKilometreRun(step, meters: meters):
            String(localized: "1 kilomètre", bundle: .module)
        case .meters(let meters):
            String(localized: "\(number(meters)) mètres", bundle: .module)
        case .reps(let reps) where reps == 1:
            String(localized: "\(reps) répétition", bundle: .module)
        case .reps(let reps):
            String(localized: "\(reps) répétitions", bundle: .module)
        case .seconds(let seconds) where seconds == 1:
            String(localized: "\(seconds) seconde", bundle: .module)
        case .seconds(let seconds):
            String(localized: "\(seconds) secondes", bundle: .module)
        }
    }

    private static func writtenTarget(_ step: MixedStep) -> String {
        switch step.target {
        case .meters(let meters) where isOneKilometreRun(step, meters: meters): "1 km"
        case .meters(let meters): "\(number(meters)) m"
        case .reps(let reps): String(localized: "\(reps) rép.", bundle: .module)
        case .seconds(let seconds): "\(seconds) s"
        }
    }

    private static func isOneKilometreRun(_ step: MixedStep, meters: Double) -> Bool {
        step.isRun && meters == 1_000
    }

    /// « 1000 », « 12,5 »: no grouping, one decimal at most.
    private static func number(_ value: Double) -> String {
        value.formatted(.number.locale(PulseLocale.current).grouping(.never).precision(.fractionLength(0...1)))
    }
}
