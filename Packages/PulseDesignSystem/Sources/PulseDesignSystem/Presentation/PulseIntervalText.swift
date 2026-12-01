import Foundation
import PulseDomain

/// Les textes d'un fractionné guidé, partagés par l'accueil, le planning, l'éditeur de programme, la course et la Live Activity.
/// À l'écran, « 400 m », « 1 min 30 » ; à l'oral, les unités en toutes lettres via `PulseSpoken`. Les distances d'un fractionné
/// restent en mètres, comme sur une piste.
public enum PulseIntervalText {
    /// « 400 m », « 1 km », « 1,5 km », « 45 s », « 1 min 30 ».
    public static func length(_ length: IntervalLength) -> String {
        switch length {
        case .seconds(let seconds): PulseFormat.restDuration(seconds: seconds)
        case .meters(let meters) where meters >= 1_000:
            String(localized: "\(PulseFormat.decimal(Double(meters) / 1_000, maxFractionDigits: 2)) km", bundle: .module)
        case .meters(let meters): String(localized: "\(meters) m", bundle: .module)
        }
    }

    /// « 400 mètres », « 1,5 kilomètre », « 1 minute 30 ».
    public static func lengthSpoken(_ length: IntervalLength) -> String {
        switch length {
        case .seconds(let seconds): PulseSpoken.duration(seconds: seconds)
        case .meters(let meters) where meters >= 1_000: PulseSpoken.kilometres(Double(meters) / 1_000)
        case .meters(let meters):
            PulseSpoken.count(meters, singular: String(localized: "mètre", bundle: .module),
                              plural: String(localized: "mètres", bundle: .module))
        }
    }

    /// « 10 min + 6 × 400 m, récup 1 min 30 + 10 min » ; sans échauffement ni récupération ni retour au calme, « 4 × 3 min ».
    public static func summary(_ workout: IntervalWorkout) -> String {
        let workout = workout.clamped
        var series = String(localized: "\(workout.repetitions) × \(length(workout.effort))", bundle: .module)
        if workout.recoverySeconds > 0, workout.repetitions > 1 {
            series = String(localized: "\(series), récup \(length(.seconds(workout.recoverySeconds)))", bundle: .module)
        }
        var parts = [series]
        if workout.warmupMinutes > 0 { parts.insert(PulseFormat.duration(minutes: workout.warmupMinutes), at: 0) }
        if workout.cooldownMinutes > 0 { parts.append(PulseFormat.duration(minutes: workout.cooldownMinutes)) }
        return parts.joined(separator: " + ")
    }

    /// « Échauffement 10 minutes, 6 fois 400 mètres, récupération 1 minute 30, retour au calme 10 minutes ».
    public static func summarySpoken(_ workout: IntervalWorkout) -> String {
        let workout = workout.clamped
        var parts: [String] = []
        if workout.warmupMinutes > 0 {
            parts.append(String(localized: "Échauffement \(PulseSpoken.duration(seconds: workout.warmupMinutes * 60))",
                                bundle: .module))
        }
        parts.append(String(localized: "\(workout.repetitions) fois \(lengthSpoken(workout.effort))", bundle: .module))
        if workout.recoverySeconds > 0, workout.repetitions > 1 {
            parts.append(String(localized: "récupération \(PulseSpoken.duration(seconds: workout.recoverySeconds))",
                                bundle: .module))
        }
        if workout.cooldownMinutes > 0 {
            parts.append(String(localized: "retour au calme \(PulseSpoken.duration(seconds: workout.cooldownMinutes * 60))",
                                bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    /// « Échauffement », « Effort 3/8 », « Récupération », « Retour au calme ».
    public static func title(_ block: IntervalBlock, repetitions: Int) -> String {
        switch block.kind {
        case .effort: String(localized: "Effort \(block.repetition)/\(repetitions)", bundle: .module)
        default: name(block.kind)
        }
    }

    /// « Effort 3 sur 8 », ou le nom du bloc.
    public static func titleSpoken(_ block: IntervalBlock, repetitions: Int) -> String {
        switch block.kind {
        case .effort: String(localized: "Effort \(PulseSpoken.outOf(block.repetition, repetitions))", bundle: .module)
        default: name(block.kind)
        }
    }

    /// « Échauffement », « Effort », « Récupération », « Retour au calme ».
    public static func name(_ kind: IntervalBlockKind) -> String {
        switch kind {
        case .warmup: String(localized: "Échauffement", bundle: .module)
        case .effort: String(localized: "Effort", bundle: .module)
        case .recovery: String(localized: "Récupération", bundle: .module)
        case .cooldown: String(localized: "Retour au calme", bundle: .module)
        }
    }
}
