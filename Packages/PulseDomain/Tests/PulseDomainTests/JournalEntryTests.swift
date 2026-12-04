import Foundation
@testable import PulseDomain
import Testing

private let t0 = Date(timeIntervalSince1970: 1_794_726_753)

@Test func journalTagsAreReadInCatalogOrderWithoutUnknownsOrDuplicates() {
    #expect(JournalTag.ordered(["sick", "alcohol", "future-tag", "alcohol"]) == [.alcohol, .sick])
    #expect(JournalTag.ordered([]) == [])
}

@Test func journalEntryOrdersItsTags() {
    let entry = JournalEntry(day: t0, tags: [.nap, .alcohol, .nap], createdAt: t0, updatedAt: t0)
    #expect(entry.tags == [.alcohol, .nap])
}

@Test func journalEntryIsEmptyWithoutTagsOrNote() {
    #expect(JournalEntry(day: t0, createdAt: t0, updatedAt: t0).isEmpty)
    #expect(JournalEntry(day: t0, note: "  \n ", createdAt: t0, updatedAt: t0).isEmpty)
    #expect(!JournalEntry(day: t0, note: "Bien dormi", createdAt: t0, updatedAt: t0).isEmpty)
    #expect(!JournalEntry(day: t0, tags: [.stress], createdAt: t0, updatedAt: t0).isEmpty)
}

@Test func journalNoteIsTrimmedAndCapped() {
    #expect(JournalEntry.cleanedNote("  ok  ") == "ok")
    #expect(JournalEntry.cleanedNote("   ") == nil)
    #expect(JournalEntry.cleanedNote(nil) == nil)
    #expect(JournalEntry.cleanedNote(String(repeating: "a", count: 400))?.count == JournalEntry.noteLimit)
}

@Test func exportDocumentCarriesJournalEntries() throws {
    var doc = ExportDocument.empty(exportedAt: t0, appVersion: "1.0 (1)", schemaVersion: 1, contentVersion: "1.0.0", locale: "fr_FR")
    #expect(doc.journalEntries.isEmpty)
    doc.journalEntries = [JournalEntry(day: t0, tags: [.alcohol, .lateMeal], note: "Anniversaire", createdAt: t0, updatedAt: t0)]
    let back = try ExportCoding.decoder().decode(ExportDocument.self, from: ExportCoding.encoder().encode(doc))
    #expect(back == doc)
}

@Test func nothingIsExclusiveOfTheOtherTags() {
    #expect(JournalTag.exclusive([.alcohol, .nothing], previous: [.alcohol]) == [.nothing])
    #expect(JournalTag.exclusive([.nothing, .stress], previous: [.nothing]) == [.stress])
    #expect(JournalTag.exclusive([.nothing], previous: []) == [.nothing])
    #expect(JournalTag.exclusive([.stress, .nap], previous: [.stress]) == [.stress, .nap])
    #expect(!JournalTag.notable.contains(.nothing) && JournalTag.notable.count == JournalTag.allCases.count - 1)
}
