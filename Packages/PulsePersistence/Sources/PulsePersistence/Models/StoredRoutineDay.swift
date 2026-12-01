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
    /// Le fractionné guidé (`IntervalWorkout` en JSON) ; `nil` pour une course libre ou une séance de musculation (V12).
    public var runIntervals: Data?
    public var program: StoredProgram?
    @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    /// `updatedAt` : celui du programme, seule source des dates d'un jour et de ses exercices.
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
        applyIntervals(day.runIntervals)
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

    /// Le fractionné n'est réécrit que s'il diffère de celui stocké. Une colonne illisible (écrite par une version plus récente,
    /// avec un cas que celle-ci ne connaît pas) n'est jamais effacée : le jour relu sans fractionné le réécrirait sans, et CloudKit
    /// effacerait le fractionné sur tous les appareils. Seul un fractionné choisi ici la remplace.
    private func applyIntervals(_ intervals: IntervalWorkout?) {
        if let stored = runIntervals {
            // swiftlint:disable:next silent_try - une colonne illisible est gardée telle quelle (documenté), déjà journalisée à la lecture
            guard let current = try? JSONDecoder().decode(IntervalWorkout.self, from: stored) else {
                if let intervals { runIntervals = CodableColumn.encode(intervals) }
                return
            }
            guard current != intervals else { return }
        } else if intervals == nil {
            return
        }
        runIntervals = intervals.flatMap { CodableColumn.encode($0) }
    }

    /// Suppression logique du jour et de ses exercices.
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
                   exercises: (exercises ?? []).filter { $0.deletedAt == nil }.sorted { $0.order < $1.order }.map { $0.toDomain() })
    }
}
