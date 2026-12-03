import Foundation
import PulseDomain
import PulseWatchLink

/// Un seul entraînement Santé par séance (spec V2c §5.6) : la montre l'écrit quand elle a mesuré toute la séance, sinon
/// l'iPhone comme aujourd'hui. À l'enregistrement, l'iPhone note une passation au lieu d'écrire ; le compte rendu de la
/// montre la solde (entraînement relié, ou écrit par l'iPhone si la montre l'a jeté), et le rattrapage solde celles dont le
/// compte rendu s'est perdu. La FC du compte rendu ne sert qu'au récap : elle est rendue, jamais stockée (§5.7).
public final class WatchHealthHandoff: Sendable {
    /// Une montre arrivée plus tard que ce délai après le début n'a mesuré qu'une partie de la séance : l'iPhone écrit.
    public static let lateJoinLimit: TimeInterval = 5 * 60
    /// La montre n'écrit jamais plus de 30 minutes après la fin : passé une heure, l'iPhone ne peut plus la doubler.
    public static let catchUpAfter: TimeInterval = 60 * 60

    private let exporter: HealthWorkoutExporter
    private let writer: any WorkoutHealthWriting
    private let workouts: any WorkoutRepository
    private let store: any WatchHandoffStore
    private let now: @Sendable () -> Date
    /// Comptes rendus et rattrapages l'un après l'autre : un rattrapage au lancement et un compte rendu qui arrive en même
    /// temps ne relisent pas la même séance avant que l'autre l'ait écrite.
    private let queue = SerialTaskQueue()

    public init(exporter: HealthWorkoutExporter, writer: any WorkoutHealthWriting, workouts: any WorkoutRepository,
                store: any WatchHandoffStore, now: @escaping @Sendable () -> Date) {
        self.exporter = exporter
        self.writer = writer
        self.workouts = workouts
        self.store = store
        self.now = now
    }

    /// Vrai si la montre doit écrire l'entraînement de cette séance enregistrée : son entraînement a commencé au plus
    /// 5 minutes après le début de la séance, et l'iPhone l'aurait écrit lui-même. Note alors la passation, avant que la fin
    /// parte vers la montre.
    public func delegatesToWatch(_ session: WorkoutSession, watchWorkoutBeganAt: Date?) -> Bool {
        guard HealthWorkoutExporter.isExportable(session), let endedAt = session.endedAt, let watchWorkoutBeganAt,
              watchWorkoutBeganAt.timeIntervalSince(session.startedAt) <= Self.lateJoinLimit else { return false }
        store.add(WatchHandoff(sessionID: session.id, endedAt: endedAt))
        return true
    }

    /// Le compte rendu de la montre : son entraînement relié à la séance, ou écrit par l'iPhone si elle l'a jeté. Rend la FC
    /// pour le récap, en mémoire seulement ; `nil` sans FC ou pour une séance inconnue, dont le compte rendu est ignoré.
    public func receive(_ report: WatchWorkoutReport) async -> WorkoutHeartRateSummary? {
        let known = try? await queue.run { () async throws -> Bool in
            guard let session = try await self.workouts.session(id: report.sessionID) else { return false }
            switch report.outcome {
            case let .saved(workoutID):
                await self.adopt(workoutID, for: session)
            case .discarded:
                // L'exportateur n'écrit qu'une séance terminée encore sans entraînement : jamais une séance abandonnée.
                _ = await self.exporter.export(session)
                self.store.remove(session.id)
            }
            return true
        }
        guard known == true else { return nil }
        return report.heartRateSummary
    }

    /// Au lancement et à chaque passage du jour : chaque passation de plus d'une heure se solde par l'entraînement de la
    /// montre trouvé dans Santé, sinon par une écriture de l'iPhone. Une séance supprimée entre-temps n'efface que sa passation.
    public func catchUp() async {
        _ = try? await queue.run {
            let now = self.now()
            for handoff in self.store.all() where now.timeIntervalSince(handoff.endedAt) > Self.catchUpAfter {
                await self.catchUp(handoff)
            }
        }
    }

    private func catchUp(_ handoff: WatchHandoff) async {
        let session: WorkoutSession?
        do {
            session = try await workouts.session(id: handoff.sessionID)
        } catch {
            // La passation reste : le prochain rattrapage relira la séance.
            logger.failure("Séance de la passation non relue", error)
            return
        }
        guard let session, session.healthKitUUID == nil else {
            store.remove(handoff.sessionID)
            return
        }
        if let workoutID = await writer.workoutID(forSession: session.id) {
            // Un lien raté garde la passation : le prochain rattrapage retrouvera le même entraînement.
            guard await exporter.link(session, workoutID: workoutID).healthKitUUID == workoutID.uuidString else { return }
        } else {
            _ = await exporter.export(session)
        }
        store.remove(handoff.sessionID)
    }

    /// Relie l'entraînement de la montre ; celui que l'iPhone aurait déjà écrit (montre longtemps hors de portée) est
    /// supprimé. Le même identifiant déjà relié ne change rien. Un lien raté garde la passation pour le rattrapage.
    private func adopt(_ workoutID: UUID, for session: WorkoutSession) async {
        if session.healthKitUUID != workoutID.uuidString {
            let linked = session.healthKitUUID == nil
                ? await exporter.link(session, workoutID: workoutID)
                : await exporter.replaceOwnWorkout(of: session, with: workoutID)
            guard linked.healthKitUUID == workoutID.uuidString else { return }
        }
        store.remove(session.id)
    }
}

extension WatchWorkoutReport {
    /// La FC du compte rendu ; `nil` quand la montre n'en a mesuré aucune.
    fileprivate var heartRateSummary: WorkoutHeartRateSummary? {
        guard averageHeartRate != nil || maxHeartRate != nil else { return nil }
        return WorkoutHeartRateSummary(average: averageHeartRate, max: maxHeartRate)
    }
}
