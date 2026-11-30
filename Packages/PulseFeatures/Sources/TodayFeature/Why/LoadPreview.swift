import Foundation
import PulseDomain
import PulseServices

/// Les charges du jour, dites sur l'écran « Pourquoi » avant que la séance démarre : le planificateur de la séance en direct est
/// lu sans rien écrire, sur le jour à faire et l'historique relu par l'accueil. Chaque exercice garde sa raison en une ligne :
/// une hausse, une charge gardée pour confirmer, un effort facile, ou une baisse (reprise, plateau, échecs répétés).
enum LoadPreview {
    // swiftlint:disable function_parameter_count
    /// Les ajustements de charge du jour ; vide si aucun exercice ne change. `nil` quand l'écran ne dit
    /// rien des hausses : un autre jour qu'optimal ou normal, une journée sans musculation, ou une hausse bloquée (score estimé,
    /// calibration en cours).
    static func adjustments(session: TodaySession, recovery: DailyRecovery, profile: UserProfile?, reading: LiveReading,
                            directory: ExerciseDirectory, now: Date, calendar: Calendar) -> [SessionAdjustment]? {
        guard recovery.category == .optimal || recovery.category == .normal, case .strength(let day) = session.plannedDay else {
            return nil
        }
        let launch = SessionLaunch.routine(day, programID: nil, recovery: recovery, originalChosen: false, profile: profile,
                                           deload: session.isDeload ? .active(since: now, until: now) : .none)
        guard launch.policy.allowsIncrease else { return nil }
        let planned = LiveSessionPlanner.session(for: launch, directory: directory, history: reading.history,
                                                 settings: reading.settings, profile: profile, now: now, recent: reading.recent,
                                                 calendar: calendar, plateaus: reading.plateaus)
        return planned.appliedAdjustments.filter { $0.kind == .load } + planned.exercises.compactMap(drop(of:))
    }

    /// La baisse d'un exercice dite comme un ajustement : « Développé couché — Plateau : on repart un peu plus léger, −10 % »,
    /// la pastille donnant l'écart de la plus lourde charge.
    static func drop(of exercise: LiveExercise) -> SessionAdjustment? {
        guard let drop = exercise.loadDrop else { return nil }
        let before = drop.originalSets.compactMap(\.weightKg).max()
        let after = exercise.sets.filter { $0.setType != .warmup }.compactMap(\.proposed.weightKg).max()
        let delta = before.flatMap { before in after.map { $0 - before } }
        return SessionAdjustment(kind: .load, reason: String(localized: "\(exercise.name) — \(drop.text)", bundle: .module),
                                 value: delta)
    }
    // swiftlint:enable function_parameter_count
}
