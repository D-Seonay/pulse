import Foundation
import PulseDesignSystem
import PulseDomain

/// The run Live Activity texts, without ActivityKit: they come only from the filtered GPS distance, the time and the pace
/// already in the activity state. Never heart rate (M8 boundary).
public enum RunActivityText {
    private static let dash = "—"

    public static var pausedTitle: String { String(localized: "En pause", bundle: .module) }
    public static var pauseTitle: String { String(localized: "Pause", bundle: .module) }
    public static var resumeTitle: String { String(localized: "Reprendre", bundle: .module) }

    /// « Interrompue »: the activity has not been updated anymore, nothing is recording the run.
    public static var interruptedTitle: String { String(localized: "Interrompue", bundle: .module) }
    public static var interruptedHint: String { String(localized: "Ouvre Pulse pour retrouver ta course", bundle: .module) }

    /// A stale activity outside a pause is interrupted; when paused, nothing runs and it does not go stale.
    public static func isInterrupted(isStale: Bool, isPaused: Bool) -> Bool {
        isStale && !isPaused
    }

    public static var pauseLabel: String { String(localized: "Mettre la course en pause", bundle: .module) }
    public static var resumeLabel: String { String(localized: "Reprendre la course", bundle: .module) }

    /// « 4,38 km »; « — » with no distance. Two fixed decimals: the width does not jump from one update to the next.
    public static func distance(_ meters: Double?) -> String {
        guard let meters, meters.isFinite else { return dash }
        let units = PulseUnits.current
        let distance = units.displayedDistance(meters: meters).formatted(
            .number.locale(PulseLocale.current).precision(.fractionLength(2)).grouping(.never))
        return "\(distance) \(units.distanceSymbol)"
    }

    /// « 5'32" /km »; « 5:32 /km » in English; « — » with no pace.
    public static func pace(_ secondsPerKm: Int?) -> String {
        guard let secondsPerKm, secondsPerKm > 0 else { return dash }
        let units = PulseUnits.current
        return "\(units.paceClock(seconds: units.paceSeconds(secondsPerKilometer: Double(secondsPerKm)))) \(units.paceSuffix)"
    }

    /// « 12:34 », « 1:02:05 »: the moving time frozen, shown when paused. When running, the system timer shows it.
    public static func elapsed(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        let pad: (Int) -> String = { $0 < 10 ? "0\($0)" : "\($0)" }
        return hours > 0 ? "\(hours):\(pad(minutes)):\(pad(rest))" : "\(minutes):\(pad(rest))"
    }

    /// « Effort 3/8 · 400 m », « Récupération · 1 min 30 »: the current block of a guided intervals run.
    public static func block(_ interval: RunActivityInterval) -> String {
        let title = PulseIntervalText.title(interval.block, repetitions: interval.repetitions)
        return "\(title) · \(PulseIntervalText.length(interval.block.length))"
    }

    /// « Effort 3 sur 8, 400 mètres ».
    public static func blockSpoken(_ interval: RunActivityInterval) -> String {
        let title = PulseIntervalText.titleSpoken(interval.block, repetitions: interval.repetitions)
        return "\(title), \(PulseIntervalText.lengthSpoken(interval.block.length))"
    }

    /// « Course Sortie facile, en pause, 24 minutes 10, 4,4 kilomètres, 5 minutes 32 par kilomètre »: everything the activity shows,
    /// with units in full words. A missing value is not spoken. The current block of a guided intervals run follows the title.
    public static func spokenSummary(_ state: RunActivityState, elapsed: Int) -> String {
        var parts = heading(state)
        if state.isPaused { parts.append(String(localized: "en pause", bundle: .module)) }
        parts.append(PulseSpoken.duration(seconds: elapsed))
        parts.append(contentsOf: spokenMetrics(state))
        return parts.joined(separator: ", ")
    }

    /// What VoiceOver reads for the activity. Running, the time is not in it: the system timer carries it and stays right between
    /// updates. Paused, the time is frozen, so it is spoken. Interrupted, it says so and reads the time of its last update.
    public static func accessibilityLabel(_ state: RunActivityState, isInterrupted: Bool = false) -> String {
        if isInterrupted {
            let parts = heading(state) + [String(localized: "interrompue", bundle: .module),
                                          PulseSpoken.duration(seconds: state.frozenElapsedSeconds)] + spokenMetrics(state)
            return parts.joined(separator: ", ")
        }
        if state.isPaused { return spokenSummary(state, elapsed: state.frozenElapsedSeconds) }
        return (heading(state) + spokenMetrics(state)).joined(separator: ", ")
    }

    private static func heading(_ state: RunActivityState) -> [String] {
        [String(localized: "Course \(state.title)", bundle: .module)] + (state.interval.map { [blockSpoken($0)] } ?? [])
    }

    private static func spokenMetrics(_ state: RunActivityState) -> [String] {
        var parts: [String] = []
        if let meters = state.distanceMeters, meters.isFinite { parts.append(PulseSpoken.kilometres(meters / 1000)) }
        if let pace = state.averagePaceSecondsPerKm, pace > 0 { parts.append(PulseSpoken.pace(secondsPerKilometer: pace)) }
        return parts
    }
}
