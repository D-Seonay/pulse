import Foundation
import PulseDomain
import SwiftData

@Model
public final class StoredProgram {
    public var id: UUID = UUID()
    public var name: String = ""
    public var templateID: String?
    public var sessionsPerWeek: Int = 0
    public var weekLayout: Data?
    public var isArchived: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \StoredRoutineDay.program) public var days: [StoredRoutineDay]? = []
    /// The block length in weeks (#247, V18); `nil` without a block.
    public var blockWeeks: Int?
    /// The first Monday of the block as a civil day, « 2026-12-14 » (V18); `nil` without a block.
    public var blockStartDayKey: String?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ program: Program) {
        id = program.id
        createdAt = program.createdAt
        apply(program)
    }

    /// Copies the fields and reconciles the days by identifier: update, creation, soft deletion.
    public func apply(_ program: Program) {
        name = program.name
        templateID = program.templateID
        sessionsPerWeek = program.sessionsPerWeek
        weekLayout = CodableColumn.encode(program.weekLayout)
        isArchived = program.isArchived
        // The block is rewritten only if its domain value changed (#291, like #215): a length from a newer version,
        // brought back into range on read, stays intact when the program is saved for something else.
        if program.block != block {
            blockWeeks = program.block?.weeks
            blockStartDayKey = program.block?.startDayKey
        }
        updatedAt = program.updatedAt
        var remaining = Dictionary((days ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for day in program.days {
            if let existing = remaining.removeValue(forKey: day.id) {
                existing.deletedAt = nil
                existing.apply(day, updatedAt: updatedAt)
            } else {
                let stored = StoredRoutineDay(day, updatedAt: updatedAt)
                stored.program = self
                days = (days ?? []) + [stored]
            }
        }
        for orphan in remaining.values where orphan.deletedAt == nil {
            orphan.markDeleted()
        }
    }

    public func toDomain() -> Program {
        Program(id: id, name: name, templateID: templateID, sessionsPerWeek: sessionsPerWeek,
                weekLayout: CodableColumn.decode([UUID?].self, from: weekLayout, default: Array(repeating: nil, count: 7)),
                isArchived: isArchived,
                days: (days ?? []).filter { $0.deletedAt == nil }.sorted { $0.order < $1.order }.map { $0.toDomain() },
                block: block, createdAt: createdAt, updatedAt: updatedAt)
    }

    /// The block, when both its fields are there; a length outside 4 to 8 weeks is brought back into range (the column
    /// keeps its value as long as the block does not change).
    private var block: TrainingBlock? {
        guard let blockWeeks, let blockStartDayKey else { return nil }
        return TrainingBlock(weeks: blockWeeks, startDayKey: blockStartDayKey)
    }
}
