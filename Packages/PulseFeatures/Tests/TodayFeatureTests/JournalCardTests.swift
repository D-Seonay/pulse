import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The « Hier soir » card on Today (#319): grouped tags, folding once answered, the folded summary and the explanation shown
/// only for the first evenings.
@MainActor
struct JournalCardTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 8)) ?? .distantPast
    }

    private func service(_ journal: InMemoryJournalRepository) -> JournalService {
        let now = now
        return JournalService(journal: journal, recovery: InMemoryRecoveryRepository(calendar: calendar),
                              workouts: InMemoryWorkoutRepository(), calendar: calendar, now: { now })
    }

    @Test func tagsComeInTwoGroupsWithNothingApart() {
        let groups = JournalText.tagGroups
        #expect(groups.map(\.title) == ["Habitudes", "État"])
        #expect(groups[0].tags == [.alcohol, .stress, .lateMeal, .lateCaffeine, .lateScreen])
        #expect(groups[1].tags == [.sick, .travel, .nap, .soreness, .disturbedNight])
        // Every tag but « Rien de particulier » sits in exactly one group.
        #expect(Set(groups.flatMap(\.tags)) == Set(JournalTag.allCases).subtracting([.nothing]))
    }

    @Test func theFoldedSummaryGivesTagsThenNote() {
        #expect(JournalText.foldedSummary(tags: [.alcohol, .stress], note: " Anniversaire de Léa ")
                == "Alcool, Stress · Anniversaire de Léa")
        #expect(JournalText.foldedSummary(tags: [.nothing], note: "") == "Rien de particulier")
        #expect(JournalText.foldedSummary(tags: [], note: "Couché tard") == "Couché tard")
        #expect(JournalText.foldedSummary(tags: [], note: "  ") == "Rien de noté")
    }

    @Test func anAnsweredEveningFoldsUntilOpenedAgain() {
        let day = 100.0
        // Nothing yet: open.
        #expect(!JournalCard.isFolded(day: day, hidden: 0, opened: 0, answered: 0))
        // Answered before the card showed: folded, until « Modifier ».
        #expect(JournalCard.isFolded(day: day, hidden: 0, opened: 0, answered: day))
        #expect(!JournalCard.isFolded(day: day, hidden: 0, opened: day, answered: day))
        // « Replier » folds whatever the rest says.
        #expect(JournalCard.isFolded(day: day, hidden: day, opened: 0, answered: 0))
        // Marks left by another evening change nothing.
        #expect(!JournalCard.isFolded(day: day, hidden: 99, opened: 0, answered: 99))
    }

    @Test func theCardExplainsItselfOnlyForTheFirstEvenings() async throws {
        let journal = InMemoryJournalRepository(calendar: calendar)
        let service = service(journal)
        let evening = service.lastEvening()
        let fresh = JournalEditorModel(service: service, day: evening)
        await fresh.load()
        #expect(fresh.notedEvenings == 0 && fresh.explainsItself)
        for offset in 1...2 {
            let day = try #require(calendar.date(byAdding: .day, value: -offset, to: evening))
            try await service.save(day: day, tags: [.nothing], note: nil)
        }
        await fresh.load()
        #expect(fresh.notedEvenings == 2 && fresh.explainsItself)
        try await service.save(day: evening, tags: [], note: "Couché tard")
        try await service.save(day: try #require(calendar.date(byAdding: .day, value: -5, to: evening)), tags: [.stress], note: nil)
        await fresh.load()
        // Counted up to three: the card stops explaining itself.
        #expect(fresh.notedEvenings == 3 && !fresh.explainsItself)
    }
}
