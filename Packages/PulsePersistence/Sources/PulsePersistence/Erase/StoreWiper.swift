import Foundation
import PulseDomain
import SwiftData

/// Suppression physique de tous les enregistrements, synchronisés puis locaux. Le miroir CloudKit propage les suppressions.
@ModelActor
actor StoreWiper {
    /// Les identifiants Apple Santé des séances de musculation Pulse, à lire avant l'effacement : l'entraînement de certaines a
    /// été écrit par la montre. Vide si la lecture échoue : l'effacement continue, ce que la montre a écrit se supprime alors
    /// depuis l'app Santé.
    func strengthWorkoutIDs() -> [UUID] {
        let pulse = SessionSource.pulse.rawValue
        let strength = SessionKind.strength.rawValue
        let descriptor = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.source == pulse && $0.kind == strength && $0.healthKitUUID != nil })
        do {
            return try modelContext.fetch(descriptor).compactMap { $0.healthKitUUID.flatMap(UUID.init(uuidString:)) }
        } catch {
            logger.failure("Entraînements des séances non relus avant l'effacement", error)
            return []
        }
    }

    func wipeAll() throws {
        try modelContext.delete(model: StoredProfile.self)
        try modelContext.delete(model: StoredProgram.self)
        try modelContext.delete(model: StoredRoutineDay.self)
        try modelContext.delete(model: StoredRoutineExercise.self)
        try modelContext.delete(model: StoredUserExercise.self)
        try modelContext.delete(model: StoredExerciseSettings.self)
        try modelContext.delete(model: StoredWorkoutSession.self)
        try modelContext.delete(model: StoredWorkoutSet.self)
        try modelContext.delete(model: StoredScheduledDay.self)
        try modelContext.delete(model: StoredDailyRecovery.self)
        try modelContext.delete(model: StoredCheckIn.self)
        try modelContext.delete(model: StoredJournalEntry.self)
        try modelContext.delete(model: StoredSupplement.self)
        try modelContext.delete(model: StoredSupplementIntake.self)
        try modelContext.delete(model: StoredBodyMeasurement.self)
        try modelContext.delete(model: StoredPersonalRecord.self)
        try modelContext.delete(model: StoredRunTrack.self)
        try modelContext.delete(model: StoredSessionPhoto.self)
        try modelContext.delete(model: StoredRecoveryReading.self)
        try modelContext.delete(model: StoredImportedWorkout.self)
        try modelContext.delete(model: StoredImportedBodyMeasurement.self)
        try modelContext.delete(model: StoredCachedHealthSample.self)
        try modelContext.delete(model: StoredHealthQueryAnchor.self)
        try modelContext.delete(model: StoredActiveSessionSnapshot.self)
        try modelContext.delete(model: StoredRunDraft.self)
        try modelContext.delete(model: StoredRunDraftChunk.self)
        try modelContext.delete(model: StoredRunHealthSummary.self)
        try modelContext.save()
    }
}
