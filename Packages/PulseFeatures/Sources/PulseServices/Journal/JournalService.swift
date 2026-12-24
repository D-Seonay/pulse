import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A day of the log (issue #140): the morning score (and the night before it), the check-in, the sessions started that day
/// and the evening journal.
public struct CarnetDay: Sendable, Equatable, Identifiable {
    /// Local midnight of the day.
    public var day: Date
    public var recovery: DailyRecovery?
    public var checkIn: CheckIn?
    /// The finished sessions started that day, in order.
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

    /// True with nothing to show: the log does not keep these days.
    public var isEmpty: Bool {
        recovery == nil && checkIn == nil && sessions.isEmpty && journal == nil
    }
}

/// A page of the log: the non-empty days of `[from, to)`, from the most recent to the oldest.
public struct CarnetPage: Sendable, Equatable {
    public var from: Date
    public var to: Date
    public var days: [CarnetDay]
}

/// The only path to the journal: the « Hier soir » card of the Today tab, the log and what weighs on recovery.
public final class JournalService: Sendable {
    /// The log is read in pages of this number of days.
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

    /// Yesterday's midnight: the evening the Today tab card talks about in the morning.
    public func lastEvening() -> Date {
        let today = calendar.startOfDay(for: now())
        return calendar.date(byAdding: .day, value: -1, to: today) ?? today
    }

    /// The entry for the civil day of `day`, if there is one.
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

    /// Saves the tags and the note of the day of `day`, and returns the entry kept; `nil` when nothing remains (entry removed).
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

    /// The log page that ends before `end` (excluded); by default, the one that ends today (included).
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

    /// What each tag, entered or detected from the sessions, changes the next day, over the last `TagImpactAnalyzer.windowDays`
    /// days.
    public func impacts() async throws -> [TagImpact] {
        try await read().impacts
    }

    /// What marked yesterday evening and whose gap the next day is clear: the « Ta soirée d'hier » section of the
    /// « Pourquoi » screen (issue #145).
    public func lastEveningImpacts() async throws -> [TagImpact] {
        let reading = try await read()
        return TagImpactAnalyzer.notable(reading.impacts, on: lastEvening(), entries: reading.entries, sessions: reading.sessions,
                                         calendar: calendar)
    }

    /// The gaps of the period, with the evenings they come from.
    private struct ImpactReading {
        var impacts: [TagImpact] = []
        var entries: [JournalEntry] = []
        var sessions: [WorkoutSession] = []
    }

    /// The evenings and mornings of the gaps period, read in parallel, and the gaps that follow from them.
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
