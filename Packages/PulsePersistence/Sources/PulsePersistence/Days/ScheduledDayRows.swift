import Foundation
import PulseDomain

extension StoredScheduledDay: DayKeyedRow {
    var day: Date { date }
    var tieBreaker: String { id.uuidString }
}

/// La semaine datée par jour civil (V15) : une ligne par jour et par programme. Deux appareils, ou un voyage, peuvent en laisser
/// plusieurs. Une ligne qui tient son jour (`ScheduledDay.holdsItsDay` : posée par l'utilisateur, validée à la main ou liée à
/// une séance faite) passe avant une ligne de règle, sinon un échange fait hors ligne perdrait son jour devant une règle écrite
/// après lui sur un autre appareil ; puis la plus récente fait foi, comme pour les scores (`DayRows`).
enum ScheduledDayRows {
    /// Les lignes par programme et par jour civil, celle qui fait foi d'abord. `guesses` faux : sans les lignes dont le jour
    /// n'est qu'estimé, pour enregistrer une clé ou retirer un doublon sans se tromper de jour.
    static func byDay(_ rows: [StoredScheduledDay], calendar: Calendar, guesses: Bool = true)
        -> [(key: String, rows: [StoredScheduledDay])] {
        Dictionary(grouping: rows, by: \.programID).values.flatMap { sameProgram in
            DayRows.byDay(sameProgram, calendar: calendar, guesses: guesses).map { key, group in
                (key: key, rows: group.count > 1 ? group.sorted(by: precedes) : group)
            }
        }
    }

    /// Vrai quand `first` fait foi devant `second` : elle tient son jour et pas l'autre ; sinon la plus récente (`updatedAt`,
    /// puis l'identifiant, le même ordre sur tous les appareils). Two rows that both hold their day: the one that records what
    /// happened (`ScheduledDay.settlesItsDay`) wins before recency (#291).
    static func precedes(_ first: StoredScheduledDay, _ second: StoredScheduledDay) -> Bool {
        let (day, other) = (first.toDomain(), second.toDomain())
        if day.holdsItsDay != other.holdsItsDay { return day.holdsItsDay }
        if day.settlesItsDay != other.settlesItsDay { return day.settlesItsDay }
        return (first.updatedAt, first.tieBreaker) > (second.updatedAt, second.tieBreaker)
    }

    /// Donne leurs clés aux lignes qui n'en ont pas et rend les doublons à retirer. Une ligne dont le jour n'est qu'estimé
    /// (écrite à minuit d'un autre fuseau) n'est pas touchée ; le jour d'origine d'un déplacement suit la même règle, et ne
    /// prend sa clé que s'il est un minuit de `calendar`.
    static func repair(_ rows: [StoredScheduledDay], calendar: Calendar) -> [StoredScheduledDay] {
        var duplicates: [StoredScheduledDay] = []
        for (key, group) in byDay(rows, calendar: calendar, guesses: false) {
            for row in group where row.dayKey == nil {
                row.dayKey = key
            }
            duplicates += group.dropFirst()
        }
        for row in rows where row.movedFromDayKey == nil {
            guard let origin = row.movedFromDate, let key = DayKey.exact(nil, day: origin, calendar: calendar) else { continue }
            row.movedFromDayKey = key
        }
        return duplicates
    }
}

extension StoredScheduledDay {
    /// La ligne relue pour `calendar` : `date` à minuit de son jour civil `key`, et l'origine d'un déplacement à minuit du sien.
    func toDomain(key: String, calendar: Calendar) -> ScheduledDay? {
        guard let date = DayKey.date(for: key, calendar: calendar) else { return nil }
        var day = toDomain()
        day.date = date
        if let origin = movedFromDate {
            let originKey = DayKey.effective(movedFromDayKey, day: origin, calendar: calendar)
            day.movedFromDate = DayKey.date(for: originKey, calendar: calendar) ?? origin
        }
        return day
    }

    /// Recopie `day` et pose les clés de son jour et du jour d'origine, lus dans `calendar`. Sur une ligne déjà enregistrée
    /// (`isNew` faux), un jour qui n'était qu'estimé à la lecture, et que `day` n'a pas changé, garde sa date et sa clé nulle :
    /// une estimation ne s'enregistre pas.
    func write(_ day: ScheduledDay, calendar: Calendar, isNew: Bool) {
        let previous = isNew ? nil : (date: date, key: dayKey, origin: movedFromDate, originKey: movedFromDayKey)
        apply(day)
        (date, dayKey) = Self.stored(day.date, replacing: previous.map { ($0.date, $0.key) }, calendar: calendar)
        if let origin = day.movedFromDate {
            let was = previous.flatMap { row in row.origin.map { ($0, row.originKey) } }
            (movedFromDate, movedFromDayKey) = Self.stored(origin, replacing: was, calendar: calendar)
        } else {
            (movedFromDate, movedFromDayKey) = (nil, nil)
        }
    }

    /// Le jour à enregistrer pour `date` : minuit de son jour civil et sa clé ; ou l'ancienne valeur, sans clé, quand elle
    /// désignait déjà ce jour par estimation.
    private static func stored(_ date: Date, replacing previous: (date: Date, key: String?)?, calendar: Calendar) -> (Date, String?) {
        let key = DayKey.key(for: date, calendar: calendar)
        if let previous, previous.key == nil, DayKey.exact(nil, day: previous.date, calendar: calendar) == nil,
           DayKey.effective(nil, day: previous.date, calendar: calendar) == key {
            return (previous.date, nil)
        }
        return (DayKey.date(for: key, calendar: calendar) ?? calendar.startOfDay(for: date), key)
    }
}
