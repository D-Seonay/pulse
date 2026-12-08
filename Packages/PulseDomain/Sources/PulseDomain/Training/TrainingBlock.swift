import Foundation

/// La phase d'une semaine de bloc (#247) : accumulation, puis une semaine d'intensification, puis une semaine de décharge prévue.
public enum BlockPhase: String, Sendable, Codable, CaseIterable {
    case accumulation
    case intensification
    case deload
}

/// Un programme organisé en bloc (#247) : de 4 à 8 semaines à partir d'un lundi. Les semaines 1 à N−2 accumulent, la semaine
/// N−1 intensifie, la semaine N décharge. Après la dernière semaine, le bloc est fini : il ne recommence pas tout seul.
public struct TrainingBlock: Sendable, Equatable, Codable {
    /// Les durées possibles, en semaines.
    public static let weekRange = 4...8

    /// La durée en semaines, ramenée dans `weekRange`.
    public var weeks: Int
    /// Le lundi de la première semaine, en jour civil « 2026-12-14 » : le même dans tous les fuseaux, comme la semaine datée.
    public var startDayKey: String

    public init(weeks: Int, startDayKey: String) {
        self.weeks = Self.clamped(weeks)
        self.startDayKey = startDayKey
    }

    /// Un bloc de `weeks` semaines qui commence le lundi de la semaine de `date`.
    public init(weeks: Int, startingWeekOf date: Date, calendar: Calendar) {
        self.init(weeks: weeks, startDayKey: CivilDay.key(for: Self.monday(of: date, calendar: calendar), calendar: calendar))
    }

    public static func clamped(_ weeks: Int) -> Int {
        min(max(weeks, weekRange.lowerBound), weekRange.upperBound)
    }

    /// La phase de la semaine `number` (à partir de 1) d'un bloc de `weeks` semaines.
    public static func phase(ofWeek number: Int, weeks: Int) -> BlockPhase {
        if number >= weeks { return .deload }
        if number == weeks - 1 { return .intensification }
        return .accumulation
    }

    // MARK: - Dates

    /// Minuit du premier lundi ; `nil` pour une clé illisible.
    public func start(calendar: Calendar) -> Date? {
        CivilDay.date(for: startDayKey, calendar: calendar)
    }

    /// Minuit du lundi qui suit la dernière semaine (exclu).
    public func end(calendar: Calendar) -> Date? {
        start(calendar: calendar).flatMap { calendar.date(byAdding: .day, value: 7 * weeks, to: $0) }
    }

    /// La semaine `number` (à partir de 1) ; `nil` hors du bloc ou pour une clé illisible.
    public func week(_ number: Int, calendar: Calendar) -> BlockWeek? {
        guard (1...weeks).contains(number), let start = start(calendar: calendar),
              let weekStart = calendar.date(byAdding: .day, value: 7 * (number - 1), to: start),
              let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) else { return nil }
        return BlockWeek(number: number, total: weeks, phase: Self.phase(ofWeek: number, weeks: weeks), start: weekStart,
                         end: weekEnd)
    }

    /// La semaine de décharge prévue, la dernière.
    public func deloadWeek(calendar: Calendar) -> BlockWeek? {
        week(weeks, calendar: calendar)
    }

    /// Où en est le bloc le jour de `date` : à venir, en cours (sa semaine) ou fini ; `nil` pour une clé illisible.
    public func position(on date: Date, calendar: Calendar) -> BlockPosition? {
        guard let start = start(calendar: calendar), let end = end(calendar: calendar) else { return nil }
        let day = calendar.startOfDay(for: date)
        if day < start { return .upcoming(start: start) }
        if day >= end { return .finished(end: end) }
        let days = calendar.dateComponents([.day], from: start, to: day).day ?? 0
        return week(days / 7 + 1, calendar: calendar).map(BlockPosition.running) ?? .finished(end: end)
    }

    /// Le même bloc relancé : même durée, à partir du lundi de `date` si c'est un lundi, sinon du lundi suivant.
    public func relaunched(on date: Date, calendar: Calendar) -> TrainingBlock {
        TrainingBlock(weeks: weeks, startingWeekOf: Self.monday(onOrAfter: date, calendar: calendar), calendar: calendar)
    }

    // MARK: - Lundis

    /// Minuit du lundi de la semaine de `date`.
    public static func monday(of date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        // `.weekday` : dimanche = 1, lundi = 2… ; l'écart au lundi va de 0 (lundi) à 6 (dimanche).
        let offset = (calendar.component(.weekday, from: day) + 5) % 7
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }

    /// Minuit du lundi qui suit `date`, strictement : un lundi donne le lundi d'après.
    public static func nextMonday(after date: Date, calendar: Calendar) -> Date {
        let monday = monday(of: date, calendar: calendar)
        return calendar.date(byAdding: .day, value: 7, to: monday) ?? monday
    }

    /// Minuit de `date` si c'est un lundi, sinon du lundi suivant.
    public static func monday(onOrAfter date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        return monday(of: day, calendar: calendar) == day ? day : nextMonday(after: day, calendar: calendar)
    }
}

/// Une semaine d'un bloc : son rang (à partir de 1) sur le total, sa phase et ses bornes (lundi minuit, lundi suivant exclu).
public struct BlockWeek: Sendable, Equatable {
    public var number: Int
    public var total: Int
    public var phase: BlockPhase
    public var start: Date
    public var end: Date

    public init(number: Int, total: Int, phase: BlockPhase, start: Date, end: Date) {
        self.number = number
        self.total = total
        self.phase = phase
        self.start = start
        self.end = end
    }
}

/// Où en est un bloc un jour donné.
public enum BlockPosition: Sendable, Equatable {
    /// Le bloc commence le lundi `start`.
    case upcoming(start: Date)
    case running(BlockWeek)
    /// La dernière semaine s'est terminée ; `end` est le lundi qui la suit.
    case finished(end: Date)
}
