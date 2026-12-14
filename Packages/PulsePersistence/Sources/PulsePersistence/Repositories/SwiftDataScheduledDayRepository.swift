import Foundation
import PulseDomain
import SwiftData

/// La semaine datée : une ligne par jour civil (« 2026-11-27 ») et par programme. Le jour se lit dans `calendar` ; une ligne
/// écrite dans un autre fuseau (voyage, autre appareil) se retrouve par sa clé et se relit à minuit de `calendar`, tout comme le
/// jour d'origine d'un déplacement. Des doublons d'un même jour (deux appareils hors ligne) se relisent comme une seule ligne :
/// celle qui tient son jour devant une ligne de règle, sinon la plus récente (`ScheduledDayRows`) ; le prochain `save` de la
/// ligne qui fait foi marque les autres supprimées.
public actor SwiftDataScheduledDayRepository: ModelActor, ScheduledDayRepository {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor
    private let calendar: Calendar

    public init(modelContainer: ModelContainer, calendar: Calendar) {
        self.modelContainer = modelContainer
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.calendar = calendar
    }

    /// Les lignes dont le jour civil, à minuit de `calendar`, tombe dans `[from, to)`, par jour puis par création.
    public func days(from: Date, to: Date) throws -> [ScheduledDay] {
        let wide = DayKey.widened(from: from, to: to)
        let (lower, upper) = (wide.from, wide.to)
        let rows = try modelContext.fetch(FetchDescriptor<StoredScheduledDay>(
            predicate: #Predicate { $0.deletedAt == nil && $0.date >= lower && $0.date < upper }))
        return ScheduledDayRows.byDay(rows, calendar: calendar)
            .compactMap { key, group in group.first?.toDomain(key: key, calendar: calendar) }
            .filter { $0.date >= from && $0.date < to }
            .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
    }

    public func save(_ day: ScheduledDay) throws {
        var stamped = day
        stamped.updatedAt = Date()
        let id = day.id
        if let existing = try modelContext.first(StoredScheduledDay.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            existing.write(stamped, calendar: calendar, isNew: false)
            try markDuplicatesDeleted(of: existing, at: stamped.updatedAt)
        } else {
            let row = StoredScheduledDay(stamped)
            row.write(stamped, calendar: calendar, isNew: true)
            modelContext.insert(row)
            try markDuplicatesDeleted(of: row, at: stamped.updatedAt)
        }
        try modelContext.saveOrRollback()
    }

    public func delete(id: UUID) throws {
        guard let stored = try modelContext.first(StoredScheduledDay.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) else {
            return
        }
        stored.deletedAt = Date()
        try modelContext.saveOrRollback()
    }

    /// Marque supprimées les autres lignes du jour civil et du programme de `row` devant lesquelles elle fait foi
    /// (`ScheduledDayRows.precedes`) ; la marque part dans iCloud. Une ligne qui tient son jour reste quand `row` est une ligne
    /// de règle. Sans les lignes dont le jour n'est qu'estimé, et rien si celui de `row` l'est.
    private func markDuplicatesDeleted(of row: StoredScheduledDay, at date: Date) throws {
        guard let key = row.dayKey else { return }
        let wide = DayKey.widened(from: row.date, to: row.date)
        let (lower, upper) = (wide.from, wide.to)
        let programID = row.programID
        let candidates = try modelContext.fetch(FetchDescriptor<StoredScheduledDay>(
            predicate: #Predicate { $0.deletedAt == nil && $0.programID == programID && $0.date >= lower && $0.date < upper }))
        let sameDay = DayRows.byDay(candidates, calendar: calendar, guesses: false)[key] ?? []
        for other in sameDay where other.id != row.id && ScheduledDayRows.precedes(row, other) {
            other.deletedAt = date
            other.updatedAt = date
        }
    }
}
