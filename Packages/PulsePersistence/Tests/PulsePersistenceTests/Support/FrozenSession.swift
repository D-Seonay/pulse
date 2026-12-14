import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData

/// A session and its sets as the V19 frozen models store them: a store written before V20 takes the frozen classes, not the
/// current ones (the set gains its distance in V20).
func frozenSession(_ session: WorkoutSession, in context: ModelContext) -> PulseSchemaV19.StoredWorkoutSession {
    let stored = PulseSchemaV19.StoredWorkoutSession()
    stored.id = session.id
    stored.startedAt = session.startedAt
    stored.endedAt = session.endedAt
    stored.kind = session.kind.rawValue
    stored.source = session.source.rawValue
    stored.status = session.status.rawValue
    stored.programID = session.programID
    stored.routineDayID = session.routineDayID
    stored.title = session.title
    stored.overallRPE = session.overallRPE
    stored.tonnageKg = session.tonnageKg
    stored.durationMinutes = session.durationMinutes
    stored.distanceMeters = session.distanceMeters
    stored.averageHeartRate = session.averageHeartRate
    stored.createdAt = session.createdAt
    stored.updatedAt = session.updatedAt
    for set in session.sets {
        let row = PulseSchemaV19.StoredWorkoutSet()
        row.id = set.id
        row.order = set.order
        row.contentExerciseID = set.exercise.contentID
        row.userExerciseID = set.exercise.userID
        row.exerciseName = set.exerciseName
        row.setType = set.setType.rawValue
        row.actualWeightKg = set.actualWeightKg
        row.actualReps = set.actualReps
        row.durationSeconds = set.durationSeconds
        row.rpe = set.rpe
        row.completedAt = set.completedAt
        row.createdAt = session.updatedAt
        row.updatedAt = session.updatedAt
        row.session = stored
        context.insert(row)
    }
    return stored
}
