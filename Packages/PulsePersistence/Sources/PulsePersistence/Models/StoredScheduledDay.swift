import Foundation
import PulseDomain
import SwiftData

/// Un jour de la semaine datée, synchronisé. `date` et `movedFromDate` sont minuit du fuseau qui a écrit la ligne ; `dayKey` et
/// `movedFromDayKey` (V15), leur jour civil, les retrouvent depuis n'importe quel fuseau. Les clés sont posées par le dépôt
/// (`write(_:calendar:)`), pas par `apply`.
@Model
public final class StoredScheduledDay {
    public var id: UUID = UUID()
    public var date: Date = Date()
    /// Ajoutée en V15 : « 2026-11-27 », le jour civil de `date` ; nulle pour une ligne d'avant, jusqu'à sa réparation.
    public var dayKey: String?
    public var programID: UUID?
    public var routineDayID: UUID?
    public var title: String = ""
    public var kind: String = ScheduledDayKind.strength.rawValue
    public var status: String = ScheduledDayStatus.planned.rawValue
    public var movedFromDate: Date?
    /// Ajoutée en V15 : le jour civil de `movedFromDate`.
    public var movedFromDayKey: String?
    public var moveReason: String?
    public var moveReasonText: String?
    public var validatedManually: Bool = false
    public var sessionID: UUID?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ day: ScheduledDay) {
        id = day.id
        createdAt = day.createdAt
        apply(day)
    }

    public func apply(_ day: ScheduledDay) {
        date = day.date
        programID = day.programID
        routineDayID = day.routineDayID
        title = day.title
        kind = day.kind.rawValue
        status = day.status.rawValue
        movedFromDate = day.movedFromDate
        moveReason = day.moveReason?.rawValue
        moveReasonText = day.moveReasonText
        validatedManually = day.validatedManually
        sessionID = day.sessionID
        updatedAt = day.updatedAt
    }

    public func toDomain() -> ScheduledDay {
        ScheduledDay(id: id, date: date, programID: programID, routineDayID: routineDayID, title: title,
                     kind: .stored(kind, default: .strength), status: .stored(status, default: .planned), movedFromDate: movedFromDate,
                     moveReason: moveReason.flatMap { MoveReason(rawValue: $0) }, moveReasonText: moveReasonText,
                     validatedManually: validatedManually, sessionID: sessionID, createdAt: createdAt, updatedAt: updatedAt)
    }
}
