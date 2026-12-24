import Foundation

/// The journal: one entry per civil day, synced like check-ins.
public protocol JournalRepository: Sendable {
    /// The entries of the days whose midnight falls in `[from, to)`, sorted by day.
    func entries(from: Date, to: Date) async throws -> [JournalEntry]
    /// Replaces the entry of the same civil day; an empty entry (`isEmpty`) deletes the day's.
    func save(_ entry: JournalEntry) async throws
}
