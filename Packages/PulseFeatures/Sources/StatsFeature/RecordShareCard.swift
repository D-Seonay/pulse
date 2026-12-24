import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The share cards of a record (Stats → Records and the profile wall): the value very large, the original set or
/// the pace, and the gain over the previous record when there is one.
public enum RecordShareCard {
    /// A strength record: « 96 kg » (estimated 1RM) or « 14 reps », with the set « 85 × 5 » and « +2,5 kg ».
    public static func strength(_ line: StrengthRecordLine, calendar: Calendar) -> ShareCardContent {
        let isReps = line.kind == .repsAtWeight
        let value = isReps
            ? String(localized: "\(Int(line.value.rounded())) reps", bundle: .module)
            : PulseUnits.current.weight(line.value, maxFractionDigits: 1)
        let label = switch line.kind {
        case .repsAtWeight: String(localized: "Répétitions", bundle: .module)
        case .maxWeight: String(localized: "Charge maximale", bundle: .module)
        case .estimatedOneRepMax: String(localized: "1RM estimé", bundle: .module)
        }
        var metrics: [ShareCardMetric] = []
        if let weight = line.weightKg, weight > 0, let reps = line.reps {
            let units = PulseUnits.current
            let load = units.weightNumber(weight, maxFractionDigits: 2)
            metrics.append(ShareCardMetric(value: "\(load) × \(reps)", label: String(localized: "Série", bundle: .module),
                                           caption: String(localized: "\(load) \(units.weightSymbol) × \(reps)", bundle: .module)))
        }
        if let gain = line.gain, gain > 0 {
            let text = isReps
                ? String(localized: "+\(Int(gain.rounded())) reps", bundle: .module)
                : "+" + PulseUnits.current.weight(gain, maxFractionDigits: 1)
            metrics.append(ShareCardMetric(value: text, label: String(localized: "Progression", bundle: .module), caption: text))
        }
        return ShareCardContent(
            eyebrow: String(localized: "Record", bundle: .module), title: line.name, subtitle: day(line.date, calendar: calendar),
            metrics: metrics, visual: .hero(value: value, label: label))
    }

    /// A best run time: « 24:13 » over 5 km, with the average pace; `nil` for a distance never covered.
    public static func run(_ best: RunBest, calendar: Calendar) -> ShareCardContent? {
        guard let seconds = best.seconds, seconds > 0, seconds.isFinite else { return nil }
        let pace = PulseUnits.current.pace(secondsPerKilometer: seconds / (best.distance.rawValue / 1_000))
        return ShareCardContent(
            eyebrow: String(localized: "Record", bundle: .module), title: title(best.distance),
            subtitle: best.date.map { day($0, calendar: calendar) } ?? "",
            metrics: [ShareCardMetric(value: pace, label: String(localized: "Allure", bundle: .module), caption: pace)],
            visual: .hero(value: StatsText.raceTime(seconds: seconds), label: String(localized: "Meilleur temps", bundle: .module)))
    }

    /// « 5 km », « 10 km », « Semi-marathon ».
    static func title(_ distance: RunDistance) -> String {
        switch distance {
        case .fiveK: String(localized: "5 km", bundle: .module)
        case .tenK: String(localized: "10 km", bundle: .module)
        case .half: String(localized: "Semi-marathon", bundle: .module)
        }
    }

    /// « mardi 24 novembre ».
    static func day(_ date: Date, calendar: Calendar) -> String {
        let style = Date.FormatStyle(locale: PulseLocale.current, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.wide).day().month(.wide)
        return date.formatted(style)
    }
}
