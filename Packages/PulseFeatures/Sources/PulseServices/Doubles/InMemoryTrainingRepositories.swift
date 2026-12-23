import Foundation
import PulseDomain
import Synchronization

/// In-memory fakes of the SwiftData training repositories: user exercises, per-exercise settings and records.

/// `save` replaces the exercise with the same `id`, `delete` removes it from reads and `all` sorts like the SwiftData repository:
/// by name (like Finder, ignoring case and accents) then by creation date. `updatedAt` stays the one it is given, where the real
/// repository sets the write time: the service tests compare it to their clock (`RepositoryContract`, #216).
public actor InMemoryUserExerciseRepository: UserExerciseRepository {
    private var stored: [UUID: UserExercise] = [:]

    public init() {}

    public func all(includeArchived: Bool) async throws -> [UserExercise] {
        stored.values
            .filter { includeArchived || !$0.isArchived }
            .sorted { lhs, rhs in
                let order = lhs.name.localizedStandardCompare(rhs.name)
                return order != .orderedSame ? order == .orderedAscending : lhs.createdAt < rhs.createdAt
            }
    }

    public func save(_ exercise: UserExercise) async throws {
        stored[exercise.id] = exercise
    }

    public func delete(id: UUID) async throws {
        stored[id] = nil
    }
}

/// Only one active record per exercise: `save` updates the existing one and keeps its `id`.
public actor InMemoryExerciseSettingsRepository: ExerciseSettingsRepository {
    private var stored: [ExerciseReference: ExerciseSettings] = [:]

    public init() {}

    public func all() async throws -> [ExerciseSettings] {
        stored.values.sorted { lhs, rhs in
            lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.id.uuidString < rhs.id.uuidString
        }
    }

    public func settings(for exercise: ExerciseReference) async throws -> ExerciseSettings? {
        stored[exercise]
    }

    public func save(_ settings: ExerciseSettings) async throws {
        var replacement = settings
        if let existing = stored[settings.exercise] {
            replacement.id = existing.id
            replacement.createdAt = existing.createdAt
        }
        stored[settings.exercise] = replacement
    }
}

/// The records in memory, from newest to oldest. `replaceAll` follows the SwiftData repository rule: a record whose key
/// (set, type, load) already exists keeps its `id` and gets the new values, the missing ones disappear, the new ones are
/// added.
public actor InMemoryPersonalRecordRepository: PersonalRecordRepository {
    private var stored: [PersonalRecord] = []

    public init() {}

    public func records(for exercise: ExerciseReference?) async throws -> [PersonalRecord] {
        stored.filter { exercise == nil || $0.exercise == exercise }.sorted { $0.date > $1.date }
    }

    public func save(_ record: PersonalRecord) async throws {
        if let index = stored.firstIndex(where: { $0.id == record.id }) {
            stored[index] = record
        } else {
            stored.append(record)
        }
    }

    public func delete(id: UUID) async throws {
        stored.removeAll { $0.id == id }
    }

    public func replaceAll(with records: [PersonalRecord]) async throws {
        stored = Self.replacing(stored, with: records)
    }

    public func replace(with records: [PersonalRecord], for exercises: Set<ExerciseReference>) async throws {
        let untouched = stored.filter { !exercises.contains($0.exercise) }
        stored = untouched + Self.replacing(stored.filter { exercises.contains($0.exercise) },
                                            with: records.filter { exercises.contains($0.exercise) })
    }

    private static func replacing(_ existing: [PersonalRecord], with records: [PersonalRecord]) -> [PersonalRecord] {
        var unmatched = existing.sorted { $0.createdAt < $1.createdAt }
        var result: [PersonalRecord] = []
        for record in records {
            var replacement = record
            if let index = unmatched.firstIndex(where: { Self.sameKey($0, record) }) {
                let existing = unmatched.remove(at: index)
                replacement.id = existing.id
                replacement.createdAt = existing.createdAt
                if Self.holdsSameValues(existing, replacement) { replacement = existing }
            }
            result.append(replacement)
        }
        return result
    }

    /// True if the recomputation brings nothing new: only the update date differs.
    private static func holdsSameValues(_ existing: PersonalRecord, _ replacement: PersonalRecord) -> Bool {
        var comparable = replacement
        comparable.updatedAt = existing.updatedAt
        return comparable == existing
    }

    /// Identity of a record from one recomputation to the next: the set, the type and the load.
    private static func sameKey(_ lhs: PersonalRecord, _ rhs: PersonalRecord) -> Bool {
        lhs.setID == rhs.setID && lhs.kind == rhs.kind && lhs.weightKg == rhs.weightKg
    }
}

/// The Hevy mapping choices in memory, for tests and previews.
public final class InMemoryHevyMappingStore: HevyMappingStore {
    private let stored: Mutex<[String: HevyMappingChoice]>

    public init(_ choices: [String: HevyMappingChoice] = [:]) {
        stored = Mutex(choices)
    }

    public func load() -> [String: HevyMappingChoice] {
        stored.withLock { $0 }
    }

    public func save(_ choices: [String: HevyMappingChoice]) {
        stored.withLock { $0 = choices }
    }
}
