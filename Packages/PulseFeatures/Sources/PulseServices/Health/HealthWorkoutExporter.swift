import Foundation
import PulseDomain

/// Writes finished Pulse sessions to Apple Health, live or entered afterward, and logged activities with their own workout
/// type, and deletes the workout of a deleted session (spec M4 §19.5). Sessions imported from Hevy and abandoned sessions
/// are never written **(builder choice)**. A failed write never holds back the session: it stays in Pulse without an Apple
/// Health workout.
public final class HealthWorkoutExporter: Sendable {
    /// The metabolic equivalent used for strength training.
    static let strengthMET = 5.0

    private let writer: any WorkoutHealthWriting
    private let workouts: any WorkoutRepository
    private let profiles: any ProfileRepository
    /// The weigh-ins, Apple Health included: the profile no longer carries the value (spec M8 §5.3).
    private let measurements: any BodyMeasurementRepository
    private let calendar: Calendar

    public init(writer: any WorkoutHealthWriting, workouts: any WorkoutRepository, profiles: any ProfileRepository,
                measurements: any BodyMeasurementRepository, calendar: Calendar) {
        self.writer = writer
        self.workouts = workouts
        self.profiles = profiles
        self.measurements = measurements
        self.calendar = calendar
    }

    public func access() async -> HealthWriteAccess {
        await writer.writeAccess()
    }

    /// The system request, after the explanation screen.
    public func requestAccess() async -> HealthWriteAccess {
        await writer.requestWriteAccess()
    }

    /// Writes the session's workout if it qualifies and if writing is allowed, saves its Apple Health identifier
    /// in the session, and returns the session reread. Otherwise, or on failure, returns the session as is.
    public func export(_ session: WorkoutSession) async -> WorkoutSession {
        guard Self.isExportable(session), let endedAt = session.endedAt, await writer.writeAccess() == .authorized else {
            return session
        }
        let weightKg = await ProfileWeightSync.currentWeight(measurements: measurements, profiles: profiles, now: endedAt,
                                                             calendar: calendar)
        let entry = StrengthWorkoutEntry(sessionID: session.id, start: session.startedAt, end: endedAt,
                                         energyKcal: Self.energyKcal(weightKg: weightKg, met: Self.met(of: session),
                                                                     from: session.startedAt, to: endedAt),
                                         activityType: session.kind == .activity ? session.activityType ?? .other : nil)
        let id: UUID
        do {
            id = try await writer.save(entry)
        } catch {
            logger.failure("Session not written to Apple Health", error)
            return session
        }
        var written = session
        written.healthKitUUID = id.uuidString
        do {
            try await workouts.save(written)
        } catch {
            // Without a saved identifier, the workout could no longer be deleted with the session: we remove it.
            logger.failure("Apple Health identifier of the session not saved", error)
            await removeWorkout(id: id)
            return session
        }
        do {
            return try await workouts.session(id: session.id) ?? written
        } catch {
            logger.failure("Written session not read back", error)
            return written
        }
    }

    /// Rewrites the workout of a session whose times were corrected: deletes the old one, then writes the new one and stores
    /// its ID. A session never written stays unwritten. If the old workout cannot be deleted, the session keeps its ID: no
    /// duplicate in Apple Health, and the old workout can still be deleted with it. Returns the session as re-read.
    public func rewriteWorkout(of session: WorkoutSession) async -> WorkoutSession {
        guard let id = session.healthKitUUID.flatMap(UUID.init(uuidString:)) else { return session }
        // Without write access the writer skips the delete silently: keep the ID so the old workout stays deletable.
        guard await writer.writeAccess() == .authorized else { return session }
        do {
            try await writer.deleteWorkout(id: id)
        } catch {
            logger.failure("Old Apple Health workout not deleted", error)
            return session
        }
        var cleared = session
        cleared.healthKitUUID = nil
        do {
            try await workouts.save(cleared)
        } catch {
            logger.failure("Session without its Apple Health workout not saved", error)
            return session
        }
        return await export(cleared)
    }

    /// Deletes the session's Apple Health workout, if there is one. A failure is ignored: the session stays deleted.
    public func removeWorkout(of session: WorkoutSession) async {
        guard let id = session.healthKitUUID.flatMap(UUID.init(uuidString:)) else { return }
        await removeWorkout(id: id)
    }

    private func removeWorkout(id: UUID) async {
        do {
            try await writer.deleteWorkout(id: id)
        } catch {
            logger.failure("Apple Health workout not deleted", error)
        }
    }

    /// A finished Pulse strength session or logged activity, with an end, not yet written.
    static func isExportable(_ session: WorkoutSession) -> Bool {
        session.source == .pulse && session.status == .completed && (session.kind == .strength || session.kind == .activity)
            && session.endedAt != nil && session.healthKitUUID == nil
    }

    /// The metabolic equivalent of the session: the activity's, otherwise strength training's.
    static func met(of session: WorkoutSession) -> Double {
        session.kind == .activity ? (session.activityType ?? .other).met : strengthMET
    }

    /// MET × weight × duration in hours; `nil` without weight.
    static func energyKcal(weightKg: Double?, met: Double = strengthMET, from start: Date, to end: Date) -> Double? {
        guard let weightKg, weightKg > 0 else { return nil }
        return met * weightKg * max(0, end.timeIntervalSince(start)) / 3_600
    }
}
