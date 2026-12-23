import Foundation
import PulseDomain
import SwiftData

/// Moves the Apple Health values written before M8a (spec M8 §5.2) out of the synced store, in three steps: nights,
/// sessions, measurements. Each step starts with a filtered query and does nothing if it comes back empty. Otherwise it goes
/// in two phases, because a `save()` is not guaranteed atomic across the two SQLite files: first the local copies, saved;
/// only then the removal on the synced side, saved separately. If that second phase fails, it is rolled back and nothing
/// left iCloud; on the next run, the day or identifier is already local and the step only clears or deletes.
/// No « déjà fait » flag.
@ModelActor
public actor SwiftDataHealthDataRelocation: HealthDataRelocating {
    /// For tests: error thrown just before saving the removal on the synced side.
    private var syncedPhaseFailure: (any Error)?

    func failSyncedPhase(with error: (any Error)?) { syncedPhaseFailure = error }

    /// The three steps are independent: each is attempted even if an earlier one failed, then the first error is rethrown.
    /// Without an error, returns true if a step moved something.
    public func relocate() throws -> Bool {
        let results = [Result { try relocateNights() }, Result { try relocateWorkouts() }, Result { try relocateMeasurements() }]
        for case .failure(let error) in results {
            throw error
        }
        // swiftlint:disable:next silent_try - les échecs ont été relancés juste avant
        return results.contains { (try? $0.get()) == true }
    }

    /// The raw values go into the day's local reading; an existing reading wins, it is more recent. The synced fields are
    /// cleared in every case, without touching `updatedAt`. A soft-deleted row is no longer readable: its values are cleared
    /// without being copied, as for sessions.
    private func relocateNights() throws -> Bool {
        let withRawValue = #Predicate<StoredDailyRecovery> { (row: StoredDailyRecovery) -> Bool in
            (row.sdnnMs != nil || row.sdnnBaselineMs != nil) || (row.restingHeartRate != nil || row.restingHeartRateBaseline != nil)
                || (row.asleepMinutes != nil || row.deepMinutes != nil)
        }
        let rows = try modelContext.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: withRawValue))
        guard !rows.isEmpty else { return false }
        try commitLocalCopies {
            let calendar = Calendar.autoupdatingCurrent
            let existing = try modelContext.fetch(FetchDescriptor<StoredRecoveryReading>())
            // `day` is unique in the local store: the same instant is never copied twice, even under another key.
            var readingDays = Set(existing.map(\.day))
            var readingKeys = Set(existing.map { Self.civilDay(of: $0, calendar: calendar) })
            // Two devices may each have created a row for the same civil day: only the first one seen for a day is copied, so live rows
            // come first, from the most recent to the oldest, so that the last write wins. Soft-deleted rows are never copied.
            let alive = rows.filter { $0.deletedAt == nil }.sorted { $0.updatedAt > $1.updatedAt }
            for row in alive {
                let key = Self.civilDay(of: row, calendar: calendar)
                guard !readingDays.contains(row.day), !readingKeys.contains(key) else { continue }
                let reading = StoredRecoveryReading(day: row.day, dayKey: row.dayKey, from: row.toDomain(), at: row.updatedAt)
                guard !reading.isEmpty else { continue }
                modelContext.insert(reading)
                readingDays.insert(row.day)
                readingKeys.insert(key)
            }
        }
        try commitSyncedRemoval {
            for row in rows {
                row.clearHealthValues()
            }
        }
        return true
    }

    /// The row's reliable civil day (`DayKey.exact`); failing that, its instant: a value whose day is only estimated must not
    /// rule out another one.
    private static func civilDay(of row: some DayKeyedRow, calendar: Calendar) -> String {
        DayKey.exact(row.dayKey, day: row.day, calendar: calendar) ?? "@\(row.day.timeIntervalSinceReferenceDate)"
    }

    /// A live run is copied locally if its identifier is not already there; then all Apple Health rows are really deleted,
    /// including those marked deleted (a soft delete leaves the values in iCloud).
    private func relocateWorkouts() throws -> Bool {
        let health = SessionSource.appleHealth.rawValue
        let rows = try modelContext.fetch(FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate { $0.source == health }))
        guard !rows.isEmpty else { return false }
        try commitLocalCopies {
            var localIDs = Set(try modelContext.fetch(FetchDescriptor<StoredImportedWorkout>()).map(\.id))
            for row in rows where row.deletedAt == nil && !localIDs.contains(row.id) {
                modelContext.insert(StoredImportedWorkout(row.toDomain()))
                localIDs.insert(row.id)
            }
        }
        try commitSyncedRemoval {
            for row in rows {
                modelContext.delete(row)
            }
        }
        return true
    }

    /// Same treatment as sessions, for Apple Health weigh-ins.
    private func relocateMeasurements() throws -> Bool {
        let health = MeasurementSource.appleHealth.rawValue
        let rows = try modelContext.fetch(FetchDescriptor<StoredBodyMeasurement>(predicate: #Predicate { $0.source == health }))
        guard !rows.isEmpty else { return false }
        try commitLocalCopies {
            var localIDs = Set(try modelContext.fetch(FetchDescriptor<StoredImportedBodyMeasurement>()).map(\.id))
            for row in rows where row.deletedAt == nil && !localIDs.contains(row.id) {
                modelContext.insert(StoredImportedBodyMeasurement(row.toDomain()))
                localIDs.insert(row.id)
            }
        }
        try commitSyncedRemoval {
            for row in rows {
                modelContext.delete(row)
            }
        }
        return true
    }

    /// First phase: writes the local copies and saves them, if there are any.
    private func commitLocalCopies(_ changes: () throws -> Void) throws {
        try commit(changes)
    }

    /// Second phase: clears or deletes on the synced side and saves it separately, once the local copies are saved.
    private func commitSyncedRemoval(_ changes: () throws -> Void) throws {
        try commit {
            try changes()
            if let syncedPhaseFailure { throw syncedPhaseFailure }
        }
    }

    /// Applies `changes` then saves if there is something to save. On error, the context is reset to the saved state: this phase
    /// is rolled back entirely, and the next step does not carry half of it.
    private func commit(_ changes: () throws -> Void) throws {
        do {
            try changes()
            if modelContext.hasChanges { try modelContext.saveOrRollback() }
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}
