import Foundation
import PulseDomain
import SwiftData

@Model
public final class StoredRoutineDay {
    public var id: UUID = UUID()
    public var order: Int = 0
    public var name: String = ""
    public var kind: String = RoutineDayKind.strength.rawValue
    public var runType: String?
    public var runTargetMinutes: Int?
    public var runTargetKm: Double?
    /// The guided intervals (`IntervalWorkout` as JSON); `nil` for a free run or a strength session (V12).
    public var runIntervals: Data?
    /// The mixed circuit of a Hyrox-style day (`MixedCircuit` as JSON); `nil` for a plain strength or run day (V22).
    public var mixedCircuit: Data?
    public var program: StoredProgram?
    @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    /// `updatedAt`: the program's, the only source of the dates of a day and its exercises.
    public init(_ day: RoutineDay, updatedAt: Date) {
        id = day.id
        createdAt = updatedAt
        apply(day, updatedAt: updatedAt)
    }

    public func apply(_ day: RoutineDay, updatedAt: Date) {
        order = day.order
        name = day.name
        kind = day.kind.rawValue
        runType = day.runType?.rawValue
        runTargetMinutes = day.runTargetMinutes
        runTargetKm = day.runTargetKm
        if let column = Self.column(runIntervals, rewrittenWith: day.runIntervals) { runIntervals = column }
        if let column = Self.column(mixedCircuit, rewrittenWith: day.mixedCircuit) { mixedCircuit = column }
        self.updatedAt = updatedAt
        var remaining = Dictionary((exercises ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for exercise in day.exercises {
            if let existing = remaining.removeValue(forKey: exercise.id) {
                existing.deletedAt = nil
                existing.apply(exercise, updatedAt: updatedAt)
            } else {
                let stored = StoredRoutineExercise(exercise, updatedAt: updatedAt)
                stored.day = self
                exercises = (exercises ?? []) + [stored]
            }
        }
        for orphan in remaining.values where orphan.deletedAt == nil {
            orphan.deletedAt = Date()
        }
    }

    /// The new content of a JSON column (intervals, circuit), or `nil` to leave it as it is: it is rewritten only if the value
    /// differs from the stored one. An unreadable column (written by a newer version, with a case this one does not know) is
    /// never erased: the day read back without the value would rewrite it without, and CloudKit would erase it on all devices.
    /// Only a value chosen here replaces it.
    private static func column<Value: Codable & Equatable>(_ stored: Data?, rewrittenWith value: Value?) -> Data?? {
        if let stored {
            // swiftlint:disable:next silent_try - an unreadable column is kept as is (documented), already logged when read
            guard let current = try? JSONDecoder().decode(Value.self, from: stored) else {
                return value.map { CodableColumn.encode($0) }
            }
            guard current != value else { return nil }
        } else if value == nil {
            return nil
        }
        return .some(value.flatMap { CodableColumn.encode($0) })
    }

    /// Soft deletion of the day and its exercises.
    func markDeleted() {
        let now = Date()
        deletedAt = now
        for exercise in exercises ?? [] where exercise.deletedAt == nil {
            exercise.deletedAt = now
        }
    }

    public func toDomain() -> RoutineDay {
        RoutineDay(id: id, order: order, name: name, kind: .stored(kind, default: .strength),
                   runType: runType.flatMap { RunType(rawValue: $0) }, runTargetMinutes: runTargetMinutes, runTargetKm: runTargetKm,
                   runIntervals: CodableColumn.decode(IntervalWorkout?.self, from: runIntervals, default: nil),
                   exercises: (exercises ?? []).filter { $0.deletedAt == nil }.sorted { $0.order < $1.order }.map { $0.toDomain() },
                   mixedCircuit: CodableColumn.decode(MixedCircuit?.self, from: mixedCircuit, default: nil))
    }
}
