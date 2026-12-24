import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine

/// A 14-day trend tile: the title, the value to remember and the series for the curve (a gap for each night without a measure).
///
/// The 14 days are a display choice (spec M3 §12), not a baseline: the Sleep tile gives the average of the nights of the last
/// 14 days, its curve and the direction of the last week against the one before. The engine has no sleep baseline:
/// `SleepScorer` scores each night against the profile's sleep goal and 20% deep sleep, and the 60 cached days
/// (`NightHistory.historyDays`) rebuild the nights, they are not averaged. The three tiles share the same window as the
/// variability baseline (`RecoveryCalculator.hrvWindowDays`) and as the gap to the average on the Night screen, so
/// they read together. Only opening the Night screen looks at the whole cache (`TodayModel.canOpenNight`).
struct TrendTile: Equatable {
    static let days = 14
    private static let dash = "\u{2014}"

    var factor: Factor
    var title: String
    var valueText: String
    /// From day − 13 to the day, `nil` for a night without a measure.
    var values: [Double?]
    var accessibilityLabel: String

    /// Variability, resting heart rate and sleep. Variability and heart rate show their last value, sleep its average.
    static func make(nights: [NightSample], day: Date, calendar: Calendar) -> [TrendTile] {
        let byDay = Dictionary(nights.map { (calendar.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { _, latest in latest })
        let window = (0..<days).map { offset -> NightSample? in
            let date = calendar.date(byAdding: .day, value: offset + 1 - days, to: calendar.startOfDay(for: day))
            return date.flatMap { byDay[$0] }
        }
        let hrv = window.map { night in night?.sdnnMs.flatMap { HRVBaseline.isValid(sdnnMs: $0) ? $0 : nil } }
        let heartRate = window.map { night in night?.restingHeartRate.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
        // An incomplete night (under 3 h recorded, #197) counts as a night without a measure.
        let sleep = window.map { night in
            night?.sleep.flatMap { SleepGoal.isIncompleteNight(asleepMinutes: $0.asleepMinutes) ? nil : Double($0.asleepMinutes) }
        }
        return [
            last(.hrv, title: String(localized: "Variabilité, 14 jours", bundle: .module), values: hrv) {
                PulseFormat.integer($0, unit: "ms")
            },
            last(.restingHeartRate, title: String(localized: "FC repos, 14 jours", bundle: .module), values: heartRate) {
                PulseFormat.integer($0, unit: "bpm")
            },
            average(.sleep, title: String(localized: "Sommeil, 14 jours", bundle: .module), values: sleep)
        ]
    }

    private static func last(_ factor: Factor, title: String, values: [Double?], format: (Double) -> String) -> TrendTile {
        let latest = values.compactMap { $0 }.last
        let spokenTitle = spokenTitle(factor)
        let label = latest.map { value -> String in
            let spoken = String(localized: "\(spokenTitle), dernière valeur \(spokenValue(factor, value))", bundle: .module)
            return withDirection(spoken, values: values)
        }
        return TrendTile(factor: factor, title: title, valueText: latest.map(format) ?? dash, values: values,
                         accessibilityLabel: label ?? noData(spokenTitle))
    }

    private static func average(_ factor: Factor, title: String, values: [Double?]) -> TrendTile {
        let present = values.compactMap { $0 }
        let mean = present.isEmpty ? nil : (present.reduce(0, +) / Double(present.count)).rounded()
        let spokenTitle = spokenTitle(factor)
        let label = mean.map { value -> String in
            let spoken = String(localized: "\(spokenTitle), moyenne \(spokenValue(factor, value))", bundle: .module)
            return withDirection(spoken, values: values)
        }
        return TrendTile(factor: factor, title: title, valueText: mean.map { PulseFormat.duration(minutes: Int($0)) } ?? dash,
                         values: values, accessibilityLabel: label ?? noData(spokenTitle))
    }

    private static func noData(_ title: String) -> String {
        String(localized: "\(title), aucune donnée", bundle: .module)
    }

    // MARK: - Spoken

    /// The title as VoiceOver says it: « Fréquence cardiaque au repos, 14 jours » (the displayed title shortens it to « FC repos »).
    static func spokenTitle(_ factor: Factor) -> String {
        switch factor {
        case .hrv: String(localized: "Variabilité, 14 jours", bundle: .module)
        case .restingHeartRate: String(localized: "Fréquence cardiaque au repos, 14 jours", bundle: .module)
        case .sleep: String(localized: "Sommeil, 14 jours", bundle: .module)
        }
    }

    /// « 44 millisecondes », « 54 battements par minute », « 7 heures 12 » (sleep is given in minutes).
    static func spokenValue(_ factor: Factor, _ value: Double) -> String {
        guard value.isFinite, abs(value) < 1e9 else { return "" }
        let rounded = Int(value.rounded())
        switch factor {
        case .hrv:
            return PulseSpoken.count(rounded, singular: String(localized: "milliseconde", bundle: .module),
                                     plural: String(localized: "millisecondes", bundle: .module))
        case .restingHeartRate:
            let beats = PulseSpoken.count(rounded, singular: String(localized: "battement", bundle: .module),
                                          plural: String(localized: "battements", bundle: .module))
            return String(localized: "\(beats) par minute", bundle: .module)
        case .sleep:
            return PulseSpoken.duration(seconds: rounded * 60)
        }
    }

    /// The trend direction: the last week against the one before.
    enum Direction: Equatable {
        case up, down, steady

        var spoken: String {
            switch self {
            case .up: String(localized: "tendance en hausse", bundle: .module)
            case .down: String(localized: "tendance en baisse", bundle: .module)
            case .steady: String(localized: "tendance stable", bundle: .module)
            }
        }
    }

    /// The trend direction: the average of the last week against the average of the week before, « stable » under a 5% gap.
    /// `nil` without two measures on each side (or without a reference average): a trend cannot be guessed.
    static func direction(of values: [Double?]) -> Direction? {
        guard values.count >= days else { return nil }
        let window = Array(values.suffix(days))
        let half = days / 2
        let older = window.prefix(half).compactMap { $0 }
        let recent = window.suffix(half).compactMap { $0 }
        guard older.count >= minimumMeasures, recent.count >= minimumMeasures else { return nil }
        let before = older.reduce(0, +) / Double(older.count)
        let after = recent.reduce(0, +) / Double(recent.count)
        guard before > 0 else { return nil }
        let change = (after - before) / before
        if change > steadyShare { return .up }
        if change < -steadyShare { return .down }
        return .steady
    }

    private static let steadyShare = 0.05
    private static let minimumMeasures = 2

    private static func withDirection(_ text: String, values: [Double?]) -> String {
        guard let direction = direction(of: values) else { return text }
        return String(localized: "\(text), \(direction.spoken)", bundle: .module)
    }
}
