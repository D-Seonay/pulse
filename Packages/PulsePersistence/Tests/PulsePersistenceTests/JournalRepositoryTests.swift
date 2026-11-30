// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

private let calendar = Fixed.calendar
private let today = calendar.startOfDay(for: Fixed.t0)
private let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!

private func entry(_ day: Date, _ tags: [JournalTag], note: String? = nil) -> JournalEntry {
    JournalEntry(day: day, tags: tags, note: note, createdAt: Fixed.t0, updatedAt: Fixed.t0)
}

@Test func journalSaveReplacesTheSameCivilDay() async throws {
    let repo = SwiftDataJournalRepository(modelContainer: try TestContainer.make(), calendar: calendar)
    let first = entry(calendar.date(bySettingHour: 22, minute: 30, second: 0, of: today)!, [.alcohol])
    try await repo.save(first)
    try await repo.save(entry(calendar.date(bySettingHour: 23, minute: 50, second: 0, of: today)!, [.stress, .lateMeal], note: " Dîner "))
    let read = try await repo.entries(from: today, to: tomorrow)
    #expect(read.count == 1)
    #expect(read[0].id == first.id && read[0].day == today)
    #expect(read[0].tags == [.stress, .lateMeal] && read[0].note == "Dîner")
    let context = ModelContext(repo.modelContainer)
    let rows = try context.fetch(FetchDescriptor<StoredJournalEntry>())
    #expect(rows.count == 1 && rows[0].dayKey == "2026-11-15")
}

@Test func emptyJournalEntryDeletesTheDay() async throws {
    let repo = SwiftDataJournalRepository(modelContainer: try TestContainer.make(), calendar: calendar)
    try await repo.save(entry(today, [.sick]))
    try await repo.save(entry(today, []))
    #expect(try await repo.entries(from: today, to: tomorrow).isEmpty)
    let context = ModelContext(repo.modelContainer)
    let rows = try context.fetch(FetchDescriptor<StoredJournalEntry>())
    #expect(rows.count == 1 && rows[0].deletedAt != nil)
}

@Test func journalEntriesAreSortedAndBoundedByDay() async throws {
    let repo = SwiftDataJournalRepository(modelContainer: try TestContainer.make(), calendar: calendar)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
    try await repo.save(entry(tomorrow, [.nap]))
    try await repo.save(entry(today, [.travel]))
    try await repo.save(entry(yesterday, [.alcohol]))
    let read = try await repo.entries(from: yesterday, to: tomorrow)
    #expect(read.map(\.tags) == [[.alcohol], [.travel]])
}

/// Deux appareils hors ligne ont écrit le même jour : la plus récente se lit, et le prochain enregistrement marque l'autre.
@Test func journalDuplicatesReadAsTheLatestAndAreRetiredOnSave() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let older = StoredJournalEntry(entry(today, [.alcohol]))
    older.dayKey = "2026-11-15"
    older.updatedAt = Fixed.t0
    let newer = StoredJournalEntry(entry(today, [.stress]))
    newer.dayKey = "2026-11-15"
    newer.updatedAt = Fixed.t1
    context.insert(older)
    context.insert(newer)
    try context.save()
    let repo = SwiftDataJournalRepository(modelContainer: container, calendar: calendar)
    #expect(try await repo.entries(from: today, to: tomorrow).map(\.tags) == [[.stress]])
    try await repo.save(entry(today, [.stress, .nap]))
    let live = try ModelContext(container).fetch(FetchDescriptor<StoredJournalEntry>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(live.count == 1 && live[0].id == newer.id)
}

@Test func unknownStoredTagsAreIgnored() throws {
    let row = StoredJournalEntry(entry(today, [.alcohol]))
    row.tags = try JSONEncoder().encode(["alcohol", "future-tag"])
    #expect(row.toDomain().tags == [.alcohol])
}
// swiftlint:enable force_unwrapping
