import Foundation
import PulseDomain
import PulseServices

/// Les charges du jour, dites sur l'écran « Pourquoi » avant que la séance démarre : le planificateur de la séance en direct est
/// lu sans rien écrire, sur le jour à faire et l'historique relu par l'accueil. Chaque exercice garde sa raison en une ligne :
/// une hausse, une charge gardée pour confirmer, un effort facile, ou une baisse (reprise, retour après une douleur, plateau,
/// échecs répétés).
enum LoadPreview {
    // swiftlint:disable function_parameter_count
    /// Les ajustements de charge du jour ; vide si aucun exercice ne change. Quand la hausse est fermée (fatigue modérée,
    /// mesurée ou estimée, ou douleur du check-in, #273), seulement les baisses, qui ont lieu quand même : une reprise, un
    /// plateau, des échecs répétés. `nil` quand l'écran n'a rien à dire des charges : une journée sans musculation, un jour de
    /// surmenage (séance remplacée), ou une hausse fermée sans aucune baisse. La raison d'une hausse fermée par la douleur se
    /// dit à part (`WhyChanges.painHold`), même sans baisse.
    static func adjustments(session: TodaySession, recovery: DailyRecovery, checkIn: CheckIn?, profile: UserProfile?,
                            reading: LiveReading, directory: ExerciseDirectory, now: Date, calendar: Calendar,
                            painReturns: Set<ExerciseReference> = []) -> [SessionAdjustment]? {
        guard recovery.category != .overreached, case .strength(let day) = session.plannedDay else { return nil }
        let launch = SessionLaunch.routine(day, programID: nil, recovery: recovery, originalChosen: false, profile: profile,
                                           checkIn: checkIn,
                                           deload: session.isDeload ? .active(since: now, until: now) : .none,
                                           block: session.block)
        let planned = LiveSessionPlanner.session(for: launch, directory: directory, history: reading.history,
                                                 settings: reading.settings, profile: profile, now: now, recent: reading.recent,
                                                 calendar: calendar, plateaus: reading.plateaus, painReturns: painReturns)
        let drops = planned.exercises.compactMap(drop(of:))
        guard launch.policy.allowsIncrease else { return drops.isEmpty ? nil : drops }
        return planned.appliedAdjustments.filter { $0.kind == .load } + drops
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
