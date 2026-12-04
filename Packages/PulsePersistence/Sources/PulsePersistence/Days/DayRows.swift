import Foundation

/// Une ligne « une par jour civil » : score, check-in, journal ou lecture de nuit.
protocol DayKeyedRow: AnyObject {
    var day: Date { get }
    var dayKey: String? { get set }
    var updatedAt: Date { get }
    /// Départage deux lignes écrites au même instant, de la même façon sur tous les appareils.
    var tieBreaker: String { get }
}

extension StoredDailyRecovery: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredCheckIn: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredJournalEntry: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredRecoveryReading: DayKeyedRow {
    var tieBreaker: String { String(day.timeIntervalSinceReferenceDate) }
}

/// Deux appareils, ou un voyage, peuvent laisser plusieurs lignes pour un même jour civil : la plus récente fait foi.
enum DayRows {
    /// Les lignes par jour civil, la plus récente d'abord (`updatedAt`, puis `tieBreaker`). `guesses` faux : sans les lignes
    /// dont le jour n'est qu'estimé (`DayKey.exact` nul), pour enregistrer une clé ou retirer un doublon sans se tromper de jour.
    static func byDay<Row: DayKeyedRow>(_ rows: [Row], calendar: Calendar, guesses: Bool = true) -> [String: [Row]] {
        var groups: [String: [Row]] = [:]
        for row in rows {
            let key = guesses ? DayKey.effective(row.dayKey, day: row.day, calendar: calendar)
                : DayKey.exact(row.dayKey, day: row.day, calendar: calendar)
            guard let key else { continue }
            groups[key, default: []].append(row)
        }
        for (key, group) in groups where group.count > 1 {
            groups[key] = group.sorted { ($0.updatedAt, $0.tieBreaker) > ($1.updatedAt, $1.tieBreaker) }
        }
        return groups
    }

    /// La plus récente de chaque jour civil, triées par jour (une clé « 2026-11-27 » se trie comme sa date).
    static func latest<Row: DayKeyedRow>(_ rows: [Row], calendar: Calendar) -> [(key: String, row: Row)] {
        byDay(rows, calendar: calendar).compactMap { key, group in group.first.map { (key: key, row: $0) } }
            .sorted { $0.key < $1.key }
    }
}
