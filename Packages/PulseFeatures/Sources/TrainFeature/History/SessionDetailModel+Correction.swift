import Foundation
import PulseDomain
import PulseServices

/// The « Modifier » sheet of a past session: the correction to open, its times check, and the save (spec M6 §8).
extension SessionDetailModel {
    /// La correction à ouvrir, depuis la séance telle qu'enregistrée.
    public func correction() -> SessionCorrection? {
        session.map(SessionCorrection.init(session:))
    }

    /// Why the correction's start and end cannot be saved now, or `nil`. Untouched times are never a problem: a session
    /// without a usable end keeps its note, RPE and sets correctable.
    public func timesProblem(of correction: SessionCorrection) -> String? {
        guard let session else { return nil }
        return Self.timesProblem(of: correction, against: session, now: environment.now())
    }

    static func timesProblem(of correction: SessionCorrection, against session: WorkoutSession, now: Date) -> String? {
        correction.timesChanged(from: session) ? correction.timesProblem(now: now) : nil
    }

    /// Enregistre la séance corrigée, relue à l'instant, puis recalcule les records et relit le détail (spec M6 §8).
    /// New times also rewrite the Apple Health workout, after the records, so a Health failure never blocks the correction.
    public func save(_ correction: SessionCorrection) async throws {
        guard let fresh = try await environment.workouts.session(id: sessionID) else { throw SessionDetailError.missing }
        if Self.timesProblem(of: correction, against: fresh, now: environment.now()) != nil {
            throw SessionDetailError.invalidTimes
        }
        let corrected = correction.applied(to: fresh, loadKind: directory.loadKind(of:), now: environment.now())
        guard corrected != fresh else { return }
        try await environment.workouts.save(corrected)
        // La séance est corrigée : les autres onglets se relisent, même si le recalcul des records échoue ensuite.
        defer { environment.onDataChanged() }
        _ = try await environment.records.recomputeAll()
        // Re-read after the records pass: the rewrite stores the session, and must keep its record marks.
        if correction.timesChanged(from: fresh), let health = environment.activeSession.health,
           let recorded = try? await environment.workouts.session(id: sessionID) {
            _ = await health.rewriteWorkout(of: recorded)
        }
        await load()
    }
}
