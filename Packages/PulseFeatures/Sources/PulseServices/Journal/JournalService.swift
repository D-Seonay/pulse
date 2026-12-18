import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Un jour du carnet (issue #140) : le score du matin (et la nuit qui le précède), le check-in, les séances commencées ce jour-là
/// et le journal du soir.
public struct CarnetDay: Sendable, Equatable, Identifiable {
    /// Minuit local du jour.
    public var day: Date
    public var recovery: DailyRecovery?
    public var checkIn: CheckIn?
    /// Les séances terminées commencées ce jour-là, dans l'ordre.
    public var sessions: [WorkoutSession]
    public var journal: JournalEntry?

    public var id: Date { day }

    public init(day: Date, recovery: DailyRecovery? = nil, checkIn: CheckIn? = nil, sessions: [WorkoutSession] = [],
                journal: JournalEntry? = nil) {
        self.day = day
        self.recovery = recovery
        self.checkIn = checkIn
        self.sessions = sessions
        self.journal = journal
    }

    /// Vrai sans rien à montrer : le carnet ne garde pas ces jours.
    public var isEmpty: Bool {
        recovery == nil && checkIn == nil && sessions.isEmpty && journal == nil
    }
}

/// Une page du carnet : les jours non vides de `[from, to)`, du plus récent au plus ancien.
public struct CarnetPage: Sendable, Equatable {
    public var from: Date
    public var to: Date
    public var days: [CarnetDay]
}

/// Le seul chemin vers le journal : la carte « Hier soir » de l'accueil, le carnet et ce qui pèse sur la récupération.
public final class JournalService: Sendable {
    /// Le carnet se lit par pages de ce nombre de jours.
    public static let pageDays = 30

    private let journal: any JournalRepository
    private let recovery: any RecoveryRepository
    private let workouts: any WorkoutRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(journal: any JournalRepository, recovery: any RecoveryRepository, workouts: any WorkoutRepository,
                calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.journal = journal
        self.recovery = recovery
        self.workouts = workouts
        self.calendar = calendar
        self.now = now
    }

    /// Minuit d'hier : le soir dont parle la carte de l'accueil le matin.
    public func lastEvening() -> Date {
        let today = calendar.startOfDay(for: now())
        return calendar.date(byAdding: .day, value: -1, to: today) ?? today
    }

    /// L'entrée du jour civil de `day`, s'il y en a une.
    public func entry(for day: Date) async throws -> JournalEntry? {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        return try await journal.entries(from: start, to: end).first
    }

    /// How many evenings hold tags or a note, counted up to `limit`: the Today card explains itself only for the first ones.
    public func notedEveningCount(limit: Int) async throws -> Int {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now())) ?? now()
        let entries = try await journal.entries(from: .distantPast, to: tomorrow)
        return min(limit, entries.filter { !$0.isEmpty }.count)
    }

    /// Enregistre les tags et la note du jour de `day`, et renvoie l'entrée gardée ; `nil` quand il ne reste rien (entrée retirée).
    @discardableResult
    public func save(day: Date, tags: [JournalTag], note: String?) async throws -> JournalEntry? {
        let start = calendar.startOfDay(for: day)
        let existing = try await entry(for: start)
        let date = now()
        let entry = JournalEntry(id: existing?.id ?? UUID(), day: start, tags: tags, note: JournalEntry.cleanedNote(note),
                                 createdAt: existing?.createdAt ?? date, updatedAt: date)
        try await journal.save(entry)
        return entry.isEmpty ? nil : entry
    }

    /// La page du carnet qui finit avant `end` (exclu) ; par défaut, celle qui finit aujourd'hui (inclus).
    public func carnet(endingBefore end: Date? = nil, days: Int = JournalService.pageDays) async throws -> CarnetPage {
        let today = calendar.startOfDay(for: now())
        let to = end.map { calendar.startOfDay(for: $0) } ?? calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let from = calendar.date(byAdding: .day, value: -max(1, days), to: to) ?? to
        async let recoveries = recovery.dailyRecoveries(from: from, to: to)
        async let checkIns = recovery.checkIns(from: from, to: to)
        async let sessions = workouts.sessions(from: from, to: to)
        async let entries = journal.entries(from: from, to: to)
        var byDay: [Date: CarnetDay] = [:]
        func update(_ date: Date, _ change: (inout CarnetDay) -> Void) {
            let key = calendar.startOfDay(for: date)
            var day = byDay[key] ?? CarnetDay(day: key)
            change(&day)
            byDay[key] = day
        }
        for item in try await recoveries { update(item.day) { $0.recovery = item } }
        for item in try await checkIns { update(item.day) { $0.checkIn = item } }
        for item in try await sessions where item.status == .completed { update(item.startedAt) { $0.sessions.append(item) } }
        for item in try await entries where !item.isEmpty { update(item.day) { $0.journal = item } }
        let days = byDay.values.filter { !$0.isEmpty }.sorted { $0.day > $1.day }
        return CarnetPage(from: from, to: to, days: days)
    }

    /// Ce que chaque tag, saisi ou détecté à partir des séances, change au lendemain, sur les `TagImpactAnalyzer.windowDays`
    /// derniers jours.
    public func impacts() async throws -> [TagImpact] {
        try await read().impacts
    }

    /// Ce qui a marqué la soirée d'hier et dont l'écart au lendemain est net : la section « Ta soirée d'hier » de l'écran
    /// « Pourquoi » (issue #145).
    public func lastEveningImpacts() async throws -> [TagImpact] {
        let reading = try await read()
        return TagImpactAnalyzer.notable(reading.impacts, on: lastEvening(), entries: reading.entries, sessions: reading.sessions,
                                         calendar: calendar)
    }

    /// Les écarts de la période, avec les soirées dont ils viennent.
    private struct ImpactReading {
        var impacts: [TagImpact] = []
        var entries: [JournalEntry] = []
        var sessions: [WorkoutSession] = []
    }

    /// Les soirées et les matins de la période des écarts, lus en parallèle, et les écarts qui en découlent.
    private func read() async throws -> ImpactReading {
        let today = calendar.startOfDay(for: now())
        guard let to = calendar.date(byAdding: .day, value: 1, to: today),
              let from = calendar.date(byAdding: .day, value: -TagImpactAnalyzer.windowDays, to: to),
              let eveningsFrom = calendar.date(byAdding: .day, value: -1, to: from) else { return ImpactReading() }
        async let entries = journal.entries(from: eveningsFrom, to: today)
        async let sessions = workouts.sessions(from: eveningsFrom, to: today)
        async let recoveries = recovery.dailyRecoveries(from: from, to: to)
        let (readEntries, readSessions) = (try await entries, try await sessions)
        let impacts = TagImpactAnalyzer.impacts(entries: readEntries, sessions: readSessions, recoveries: try await recoveries,
                                                calendar: calendar)
        return ImpactReading(impacts: impacts, entries: readEntries, sessions: readSessions)
    }
}
