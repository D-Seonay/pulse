import Foundation

public protocol PersonalRecordRepository: Sendable {
    /// All records, or those of one exercise, sorted by descending date.
    func records(for exercise: ExerciseReference?) async throws -> [PersonalRecord]
    func save(_ record: PersonalRecord) async throws
    func delete(id: UUID) async throws
    /// Replaces the whole set of records with those of the recomputation. A record whose key (`setID`, `kind`, `weightKg`) already exists
    /// keeps its row (same `id`, values updated), missing ones are deleted, new ones inserted.
    func replaceAll(with records: [PersonalRecord]) async throws
    /// The same rule, limited to the records of these `exercises`: those of other exercises are neither compared nor touched, and a
    /// record passed for another exercise is ignored. Recomputing an added session only redoes its exercises (#214).
    func replace(with records: [PersonalRecord], for exercises: Set<ExerciseReference>) async throws
}
