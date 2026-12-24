import Foundation
import PulseDomain
import PulseServices

/// The day's loads, said on the « Pourquoi » screen before the session starts: the live session planner is
/// read without writing anything, on the day to do and the history reread by the Today tab. Each exercise keeps its reason in one line:
/// an increase, a load kept to confirm, an easy effort, or a decrease (restart, return after a pain, plateau,
/// repeated failures).
enum LoadPreview {
    // swiftlint:disable function_parameter_count
    /// The day's load adjustments; empty if no exercise changes. When the increase is closed (moderate fatigue,
    /// measured or estimated, or check-in pain, #273), only the decreases, which happen anyway: a restart, a
    /// plateau, repeated failures. `nil` when the screen has nothing to say about loads: a day without strength, an
    /// overreaching day (session replaced), or a closed increase with no decrease. The reason for an increase closed by pain is
    /// said separately (`WhyChanges.painHold`), even without a decrease.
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

    /// An exercise's decrease said as an adjustment: « Développé couché — Plateau : on repart un peu plus léger, −10 % »,
    /// the pill giving the gap of the heaviest load.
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
