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
    /// La durée du bloc en semaines (#247, V18) ; `nil` sans bloc.
    public var blockWeeks: Int?
    /// Le premier lundi du bloc en jour civil, « 2026-12-14 » (V18) ; `nil` sans bloc.
    public var blockStartDayKey: String?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ program: Program) {
        id = program.id
        createdAt = program.createdAt
        apply(program)
    }

    /// Recopie les champs et réconcilie les jours par identifiant : mise à jour, création, suppression logique.
    public func apply(_ program: Program) {
        name = program.name
        templateID = program.templateID
        sessionsPerWeek = program.sessionsPerWeek
        weekLayout = CodableColumn.encode(program.weekLayout)
        isArchived = program.isArchived
        // Le bloc n'est réécrit que si sa valeur de domaine a changé (#291, comme #215) : une durée d'une version plus récente,
        // ramenée dans la plage à la lecture, reste intacte quand on enregistre le programme pour autre chose.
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

    /// Le bloc, quand ses deux champs sont là ; une durée hors de 4 à 8 semaines est ramenée dans la plage (la colonne, elle,
    /// garde sa valeur tant que le bloc ne change pas).
    private var block: TrainingBlock? {
        guard let blockWeeks, let blockStartDayKey else { return nil }
        return TrainingBlock(weeks: blockWeeks, startDayKey: blockStartDayKey)
    }
}
