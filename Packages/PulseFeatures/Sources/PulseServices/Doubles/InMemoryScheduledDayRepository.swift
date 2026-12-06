import Foundation
import PulseDomain

/// La semaine datée en mémoire, par jour civil comme le dépôt SwiftData (#210) : chaque ligne garde la clé de son jour
/// (« 2026-11-27 ») et celle du jour d'origine d'un déplacement, lues dans `calendar` à l'enregistrement. `days(from:to:)` les
/// relit à minuit de `calendar` : après `travel(to:)`, une séance placée, déplacée ou validée reste sur son jour. Une seule
/// ligne par jour et par programme : la dernière enregistrée remplace les autres.
public actor InMemoryScheduledDayRepository: ScheduledDayRepository {
    private struct Row {
        var day: ScheduledDay
        var dayKey: String
        var movedFromDayKey: String?
        /// L'ordre d'enregistrement : la ligne la plus récente d'un jour fait foi.
        var sequence: Int
    }

    private var stored: [UUID: Row] = [:]
    private var calendar: Calendar
    private var sequence = 0

    public init(_ days: [ScheduledDay] = [], calendar: Calendar) {
        self.calendar = calendar
        var rows: [UUID: Row] = [:]
        for (index, day) in days.enumerated() {
            rows[day.id] = Self.row(day, calendar: calendar, sequence: index)
        }
        stored = rows
        sequence = days.count
    }

    /// L'appareil change de fuseau (ou de calendrier) : les lignes gardent leur jour civil.
    public func travel(to calendar: Calendar) {
        self.calendar = calendar
    }

    /// Les lignes dont le jour civil, à minuit de `calendar`, tombe dans `[from, to)`, par jour puis par création.
    public func days(from: Date, to: Date) async throws -> [ScheduledDay] {
        var latest: [String: Row] = [:]
        for row in stored.values {
            let slot = "\(row.dayKey)|\(row.day.programID?.uuidString ?? "")"
            if let current = latest[slot], current.sequence > row.sequence { continue }
            latest[slot] = row
        }
        return latest.values.compactMap { row -> ScheduledDay? in
            guard let date = CivilDay.date(for: row.dayKey, calendar: calendar), date >= from, date < to else { return nil }
            var day = row.day
            day.date = date
            day.movedFromDate = row.movedFromDayKey.flatMap { CivilDay.date(for: $0, calendar: calendar) }
            return day
        }
        .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
    }

    /// Enregistre la ligne sur son jour civil ; les autres lignes de ce jour et de ce programme sont retirées, comme la marque
    /// de suppression du dépôt SwiftData. `updatedAt` reste celui de l'appelant, pour que les tests le comparent à leur horloge.
    public func save(_ day: ScheduledDay) async throws {
        sequence += 1
        let row = Self.row(day, calendar: calendar, sequence: sequence)
        for (id, other) in stored where id != day.id && other.dayKey == row.dayKey && other.day.programID == day.programID {
            stored[id] = nil
        }
        stored[day.id] = row
    }

    public func delete(id: UUID) async throws {
        stored[id] = nil
    }

    private static func row(_ day: ScheduledDay, calendar: Calendar, sequence: Int) -> Row {
        Row(day: day, dayKey: CivilDay.key(for: day.date, calendar: calendar),
            movedFromDayKey: day.movedFromDate.map { CivilDay.key(for: $0, calendar: calendar) }, sequence: sequence)
    }
}
