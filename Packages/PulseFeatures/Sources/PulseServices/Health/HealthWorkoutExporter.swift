import Foundation
import PulseDomain

/// Écrit dans Apple Santé les séances Pulse terminées, en direct ou saisies après coup, et supprime l'entraînement d'une séance
/// supprimée (spec M4 §19.5). Les séances importées de Hevy et les séances abandonnées ne sont jamais écrites **(choix du
/// constructeur)**. Une écriture ratée ne retient jamais la séance : elle reste dans Pulse sans entraînement Apple Santé.
public final class HealthWorkoutExporter: Sendable {
    /// L'équivalent métabolique retenu pour la musculation.
    static let strengthMET = 5.0

    private let writer: any WorkoutHealthWriting
    private let workouts: any WorkoutRepository
    private let profiles: any ProfileRepository
    /// Les pesées, Apple Santé comprise : le profil n'en porte plus la valeur (spec M8 §5.3).
    private let measurements: any BodyMeasurementRepository
    private let calendar: Calendar
    /// L'envoi des suppressions à la montre ; `nil` sans montre.
    private let watchDeletion: (any WatchWorkoutDeletionForwarding)?

    public init(writer: any WorkoutHealthWriting, workouts: any WorkoutRepository, profiles: any ProfileRepository,
                measurements: any BodyMeasurementRepository, calendar: Calendar,
                watchDeletion: (any WatchWorkoutDeletionForwarding)? = nil) {
        self.writer = writer
        self.workouts = workouts
        self.profiles = profiles
        self.measurements = measurements
        self.calendar = calendar
        self.watchDeletion = watchDeletion
    }

    public func access() async -> HealthWriteAccess {
        await writer.writeAccess()
    }

    /// La FC moyenne et maximale de l'entraînement Santé d'une séance, lue à l'affichage et jamais gardée (spec V2c §5.7) ;
    /// `nil` sans lecture permise ou sans échantillon.
    public func heartRateSummary(workoutID: UUID) async -> WorkoutHeartRateSummary? {
        await writer.heartRateSummary(workoutID: workoutID)
    }

    /// La demande système, après l'écran d'explication.
    public func requestAccess() async -> HealthWriteAccess {
        await writer.requestWriteAccess()
    }

    /// Écrit l'entraînement de la séance si elle s'y prête et si l'écriture est permise, enregistre son identifiant Apple Santé
    /// dans la séance, et rend la séance relue. Sinon, ou en cas d'échec, rend la séance telle quelle.
    ///
    /// La séance est relue avant d'écrire, puis juste avant d'enregistrer l'identifiant : un entraînement relié pendant
    /// l'écriture (compte rendu de la montre, spec V2c §5.6) l'emporte, et celui que l'iPhone vient d'écrire est retiré ; une
    /// séance supprimée entre-temps n'est pas recréée. Une relecture ratée fait écrire sur la séance donnée, comme avant la montre.
    public func export(_ session: WorkoutSession) async -> WorkoutSession {
        guard let current = await reread(session) else { return session }
        guard Self.isExportable(current), let endedAt = current.endedAt, await writer.writeAccess() == .authorized else {
            return current
        }
        let weightKg = await ProfileWeightSync.currentWeight(measurements: measurements, profiles: profiles, now: endedAt,
                                                             calendar: calendar)
        let entry = StrengthWorkoutEntry(sessionID: current.id, start: current.startedAt, end: endedAt,
                                         energyKcal: Self.energyKcal(weightKg: weightKg, from: current.startedAt, to: endedAt))
        let id: UUID
        do {
            id = try await writer.save(entry)
        } catch {
            logger.failure("Séance non écrite dans Apple Santé", error)
            return current
        }
        let latest = await reread(current)
        guard var written = latest, written.healthKitUUID == nil else {
            // Relié entre-temps, ou supprimé : notre entraînement serait un second, ou n'aurait plus de séance.
            await removeOwnWorkout(id: id)
            return latest ?? current
        }
        written.healthKitUUID = id.uuidString
        do {
            try await workouts.save(written)
        } catch {
            // Sans identifiant enregistré, l'entraînement ne pourrait plus être supprimé avec la séance : on le retire.
            logger.failure("Identifiant Apple Santé de la séance non enregistré", error)
            await removeOwnWorkout(id: id)
            return current
        }
        return await reread(written) ?? written
    }

    /// Enregistre dans la séance l'identifiant d'un entraînement écrit par la montre, sans rien écrire dans Apple Santé
    /// (spec V2c §5.6), et rend la séance relue ; `nil` en cas d'échec. La séance est relue juste avant, et n'est reliée que si
    /// son entraînement est encore celui de `session` (lue par l'appelant, qui a décidé quoi remplacer) : un entraînement écrit
    /// par l'iPhone entre-temps ferait sinon un orphelin, et une séance supprimée n'est pas recréée. Déjà reliée à `workoutID`,
    /// elle est rendue telle quelle.
    public func link(_ session: WorkoutSession, workoutID: UUID) async -> WorkoutSession? {
        do {
            guard var linked = try await workouts.session(id: session.id) else { return nil }
            if linked.healthKitUUID == workoutID.uuidString { return linked }
            guard linked.healthKitUUID == session.healthKitUUID else {
                logger.error("Entraînement de la séance changé avant le lien de celui de la montre, relié plus tard")
                return nil
            }
            linked.healthKitUUID = workoutID.uuidString
            try await workouts.save(linked)
            return (try? await workouts.session(id: session.id)) ?? linked
        } catch {
            logger.failure("Entraînement de la montre non relié à la séance", error)
            return nil
        }
    }

    /// La séance relue ; `nil` si elle a été supprimée ; la séance donnée si la lecture échoue.
    private func reread(_ session: WorkoutSession) async -> WorkoutSession? {
        do {
            return try await workouts.session(id: session.id)
        } catch {
            logger.failure("Séance non relue avant l'écriture dans Apple Santé", error)
            return session
        }
    }

    /// Supprime un entraînement écrit par l'iPhone ; rend `false` en cas d'échec.
    @discardableResult
    public func removeOwnWorkout(id: UUID) async -> Bool {
        do {
            try await writer.deleteWorkout(id: id)
            return true
        } catch {
            logger.failure("Entraînement Apple Santé non supprimé", error)
            return false
        }
    }

    /// Demande à la montre de supprimer un entraînement qu'elle a écrit ; rien sans montre.
    public func forwardDeletionToWatch(workoutID: UUID) async {
        await watchDeletion?.forwardDeletion(workoutID: workoutID)
    }

    /// Supprime l'entraînement Apple Santé de la séance, s'il y en a un. Un échec est ignoré : la séance reste supprimée.
    /// La suppression part aussi vers la montre, toujours : l'iPhone ne peut pas supprimer ce qu'elle a écrit (spec V2c §12 a),
    /// et elle n'a pas d'effet sur un entraînement de l'iPhone.
    public func removeWorkout(of session: WorkoutSession) async {
        guard let id = session.healthKitUUID.flatMap(UUID.init(uuidString:)) else { return }
        await removeOwnWorkout(id: id)
        await forwardDeletionToWatch(workoutID: id)
    }

    /// Une séance Pulse terminée, avec une fin, pas encore écrite.
    static func isExportable(_ session: WorkoutSession) -> Bool {
        session.source == .pulse && session.status == .completed && session.kind == .strength && session.endedAt != nil
            && session.healthKitUUID == nil
    }

    /// 5 MET × poids × durée en heures ; `nil` sans poids.
    static func energyKcal(weightKg: Double?, from start: Date, to end: Date) -> Double? {
        guard let weightKg, weightKg > 0 else { return nil }
        return strengthMET * weightKg * max(0, end.timeIntervalSince(start)) / 3_600
    }
}
