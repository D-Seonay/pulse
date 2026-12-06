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
    /// La montre n'écrit jamais plus de 30 minutes après la fin (`WatchSessionModel.writeWindowAfterEnd`).
    public static let watchWriteWindow: TimeInterval = 30 * 60
    /// Passé une heure après la fin, l'iPhone ne peut plus doubler la montre.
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
    /// 5 minutes après le début de la séance, la fin est assez récente pour qu'elle écrive encore (une séance oubliée, close à
    /// l'heure proposée, a été jetée par la montre depuis longtemps), et l'iPhone l'aurait écrit lui-même. Note alors la
    /// passation, avant que la fin parte vers la montre.
    public func delegatesToWatch(_ session: WorkoutSession, watchWorkoutBeganAt: Date?) -> Bool {
        guard HealthWorkoutExporter.isExportable(session), let endedAt = session.endedAt, let watchWorkoutBeganAt,
              watchWorkoutBeganAt.timeIntervalSince(session.startedAt) <= Self.lateJoinLimit,
              now().timeIntervalSince(endedAt) <= Self.watchWriteWindow else { return false }
        store.add(WatchHandoff(sessionID: session.id, endedAt: endedAt))
        return true
    }

    /// L'entraînement d'une séance enregistrée que l'iPhone écrit lui-même (montre absente, arrivée tard, ou qui ne s'est pas
    /// signalée à temps), dans la file des comptes rendus : un compte rendu de la montre qui arrive pendant l'écriture attend
    /// qu'elle finisse, puis relit la séance. Sans cela, un « écrit » relierait l'entraînement de la montre que l'écriture de
    /// l'iPhone écraserait aussitôt, et un « jeté » ferait écrire l'iPhone une seconde fois.
    public func export(_ session: WorkoutSession) async -> WorkoutSession {
        (try? await queue.run { await self.exporter.export(session) }) ?? session
    }

    /// Le compte rendu de la montre : son entraînement relié à la séance, ou écrit par l'iPhone si elle l'a jeté. Rend la FC
    /// pour le récap, en mémoire seulement ; `nil` sans FC ou pour une séance inconnue. Un entraînement écrit pour une séance
    /// supprimée entre-temps est renvoyé à la montre pour suppression ; un compte rendu « jeté » d'une séance inconnue est
    /// ignoré. Une séance illisible garde le compte rendu « écrit » dans la passation, rejoué au rattrapage.
    public func receive(_ report: WatchWorkoutReport) async -> WorkoutHeartRateSummary? {
        let known = try? await queue.run { () async throws -> Bool in
            let session: WorkoutSession?
            do {
                session = try await self.workouts.session(id: report.sessionID)
            } catch {
                logger.failure("Séance du compte rendu de la montre non relue", error)
                if case let .saved(workoutID) = report.outcome {
                    self.store.add(self.pending(report.sessionID, watchWorkoutID: workoutID))
                }
                return true
            }
            switch report.outcome {
            case let .saved(workoutID):
                await self.settle(self.pending(report.sessionID, watchWorkoutID: workoutID), session: session)
            case .discarded:
                // L'exportateur n'écrit qu'une séance terminée encore sans entraînement : jamais une séance abandonnée.
                guard let session else { return false }
                await self.writeOrKeep(session)
            }
            return session != nil
        }
        guard known == true else { return nil }
        return report.heartRateSummary
    }

    /// Au lancement et à chaque passage du jour : chaque passation de plus d'une heure se solde par l'entraînement de la
    /// montre trouvé dans Santé, sinon par une écriture de l'iPhone ; un compte rendu resté en suspens est rejoué sans
    /// attendre. Une séance ou une recherche Santé illisible (iPhone verrouillé) garde la passation pour la fois suivante.
    public func catchUp() async {
        _ = try? await queue.run {
            let now = self.now()
            for handoff in self.store.all()
            where handoff.hasPendingWork || now.timeIntervalSince(handoff.endedAt) > Self.catchUpAfter {
                do {
                    try await self.catchUp(handoff)
                } catch {
                    logger.failure("Passation de la montre non rattrapée", error)
                }
            }
        }
    }

    private func catchUp(_ handoff: WatchHandoff) async throws {
        let session = try await workouts.session(id: handoff.sessionID)
        if handoff.hasPendingWork {
            await settle(handoff, session: session)
        } else if let session {
            guard session.healthKitUUID == nil else {
                store.remove(handoff.sessionID)
                return
            }
            if let workoutID = try await writer.workoutID(forSession: session.id) {
                var found = handoff
                found.watchWorkoutID = workoutID
                await settle(found, session: session)
            } else {
                await writeOrKeep(session)
            }
        } else {
            // Séance supprimée : l'entraînement que la montre aurait écrit n'a plus de séance, elle le supprime.
            if let workoutID = try await writer.workoutID(forSession: handoff.sessionID) {
                await exporter.forwardDeletionToWatch(workoutID: workoutID)
            }
            store.remove(handoff.sessionID)
        }
    }

    /// L'iPhone écrit l'entraînement que la montre n'a pas écrit, puis solde la passation : écrit, plus rien à écrire (séance
    /// abandonnée, passée ou déjà reliée), ou sans accès en écriture (le rattrapage n'y pourrait rien). Une écriture ratée
    /// (iPhone verrouillé) garde la passation, que le rattrapage refera.
    private func writeOrKeep(_ session: WorkoutSession) async {
        let exported = await exporter.export(session)
        if HealthWorkoutExporter.isExportable(exported), await exporter.access() == .authorized {
            return logger.error("Entraînement de la séance non écrit par l'iPhone, passation gardée pour le rattrapage")
        }
        store.remove(session.id)
    }

    /// La passation de la séance, ou une nouvelle si elle n'en a plus (l'iPhone a déjà écrit), avec l'entraînement de la
    /// montre à relier.
    private func pending(_ sessionID: UUID, watchWorkoutID: UUID) -> WatchHandoff {
        var handoff = store.all().first { $0.sessionID == sessionID } ?? WatchHandoff(sessionID: sessionID, endedAt: now())
        handoff.watchWorkoutID = watchWorkoutID
        return handoff
    }

    /// Mène au bout un entraînement de la montre connu : le relier, puis supprimer celui que l'iPhone avait écrit (montre
    /// longtemps hors de portée). Chaque étape est notée dans la passation avant d'être tentée : ce qui échoue y reste, et le
    /// rattrapage le rejoue jusqu'à un seul entraînement relié. Le même identifiant déjà relié ne change rien. Sans séance
    /// (supprimée entre-temps), la montre est priée de supprimer son entraînement.
    private func settle(_ handoff: WatchHandoff, session: WorkoutSession?) async {
        var pending = handoff
        if let watchWorkout = pending.watchWorkoutID {
            if let session {
                if session.healthKitUUID != watchWorkout.uuidString {
                    if let own = session.healthKitUUID.flatMap(UUID.init(uuidString:)) { pending.replacedWorkoutID = own }
                    store.add(pending)
                    guard await exporter.link(session, workoutID: watchWorkout) != nil else { return }
                }
            } else {
                await exporter.forwardDeletionToWatch(workoutID: watchWorkout)
            }
            pending.watchWorkoutID = nil
        }
        if let replaced = pending.replacedWorkoutID {
            store.add(pending)
            guard await exporter.removeOwnWorkout(id: replaced) else { return }
        }
        store.remove(pending.sessionID)
    }
}

extension WatchWorkoutReport {
    /// La FC du compte rendu ; `nil` quand la montre n'en a mesuré aucune.
    fileprivate var heartRateSummary: WorkoutHeartRateSummary? {
        guard averageHeartRate != nil || maxHeartRate != nil else { return nil }
        return WorkoutHeartRateSummary(average: averageHeartRate, max: maxHeartRate)
    }
}
