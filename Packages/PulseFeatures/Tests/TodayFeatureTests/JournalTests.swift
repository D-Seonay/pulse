// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing
@testable import TodayFeature

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()
/// Le jeudi 19 novembre 2026, 8 h.
private let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 8))!
private let today = calendar.startOfDay(for: now)
private let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

private func service(_ journal: InMemoryJournalRepository = InMemoryJournalRepository(calendar: calendar),
                     recovery: InMemoryRecoveryRepository = InMemoryRecoveryRepository(calendar: calendar)) -> JournalService {
    JournalService(journal: journal, recovery: recovery, workouts: InMemoryWorkoutRepository(), calendar: calendar,
                   now: { now })
}

private func effect(_ metric: TagImpactMetric, tagged: Double, other: Double, size: Double) -> TagImpactEffect {
    TagImpactEffect(metric: metric, taggedMean: tagged, otherMean: other, relativeChange: (tagged - other) / other,
                    effectSize: size, taggedCount: 6, otherCount: 20)
}

@MainActor
struct JournalEditorModelTests {
    @Test func loadsTheEveningAndSavesEachChange() async throws {
        let journal = InMemoryJournalRepository(calendar: calendar, entries: [
            JournalEntry(day: yesterday, tags: [.alcohol], note: "Anniversaire", createdAt: now, updatedAt: now)
        ])
        let model = JournalEditorModel(service: service(journal), day: yesterday)
        await model.load()
        #expect(model.tags == [.alcohol] && model.note == "Anniversaire" && model.hasLoaded)
        await model.setTags([.alcohol, .lateMeal])
        model.note = "  Anniversaire, dîner tard "
        await model.commitNote()
        let saved = try #require(try await journal.entries(from: yesterday, to: today).first)
        #expect(saved.tags == [.alcohol, .lateMeal] && saved.note == "Anniversaire, dîner tard")
    }

    @Test func clearingEverythingRemovesTheEntry() async throws {
        let journal = InMemoryJournalRepository(calendar: calendar, entries: [
            JournalEntry(day: yesterday, tags: [.stress], createdAt: now, updatedAt: now)
        ])
        let model = JournalEditorModel(service: service(journal), day: yesterday)
        await model.load()
        await model.setTags([])
        #expect(try await journal.entries(from: yesterday, to: today).isEmpty)
    }

    @Test func anotherEveningStartsBlank() async {
        let journal = InMemoryJournalRepository(calendar: calendar, entries: [
            JournalEntry(day: yesterday, tags: [.stress], createdAt: now, updatedAt: now)
        ])
        let model = JournalEditorModel(service: service(journal), day: yesterday)
        await model.load()
        await model.load(day: today)
        #expect(model.day == today && model.tags.isEmpty && model.note.isEmpty)
    }

    @Test func savingCallsBackOnlyWhenSomethingChanged() async {
        let model = JournalEditorModel(service: service(), day: yesterday)
        var calls = 0
        model.onSaved = { calls += 1 }
        await model.load()
        await model.commitNote()
        await model.setTags([])
        #expect(calls == 0)
        await model.setTags([.nap])
        #expect(calls == 1 && model.orderedTags == [.nap])
    }
}

@MainActor
struct CarnetModelTests {
    @Test func loadsDaysAndImpactsThenPagesBack() async throws {
        let recovery = InMemoryRecoveryRepository(calendar: calendar)
        try await recovery.save(DailyRecovery(day: today, score: 72, category: .normal, isEstimated: false, calibration: .ready,
                                              createdAt: now, updatedAt: now))
        let old = calendar.date(byAdding: .day, value: -45, to: today)!
        try await recovery.save(DailyRecovery(day: old, score: 50, category: .moderateFatigue, isEstimated: false,
                                              calibration: .ready, createdAt: now, updatedAt: now))
        let model = CarnetModel(service: service(recovery: recovery), calendar: calendar) { _ in "" }
        await model.load()
        #expect(model.days.map(\.day) == [today] && model.canLoadMore)
        await model.loadMore()
        #expect(model.days.map(\.day) == [today, old])
        await model.loadMore()
        await model.loadMore()
        await model.loadMore()
        #expect(!model.canLoadMore)
    }

    @Test func editingAnEveningReloadsTheCarnet() async throws {
        let model = CarnetModel(service: service(), calendar: calendar) { _ in "" }
        await model.load()
        #expect(model.days.isEmpty)
        await model.editor(for: yesterday).setTags([.travel])
        await model.reload()
        #expect(model.day(yesterday)?.journal?.tags == [.travel])
    }
}

struct JournalTextTests {
    @Test func effectsAreWrittenWithTheirDirectionAndPercent() {
        #expect(JournalText.effect(effect(.hrv, tagged: 43, other: 50, size: -1)) == "VFC 14\u{202F}% plus basse")
        #expect(JournalText.effect(effect(.restingHeartRate, tagged: 60, other: 55, size: 1)) == "FC au repos 9\u{202F}% plus haute")
        #expect(JournalText.effect(effect(.sleep, tagged: 420, other: 450, size: -0.6)) == "Sommeil 7\u{202F}% plus court")
        #expect(JournalText.effect(effect(.score, tagged: 70.1, other: 70, size: 0.01)) == "Score à peu près égal")
    }

    @Test func summarySaysWhatIsMissingOrWhatChanges() {
        let few = TagImpact(tag: .alcohol, taggedCount: 3, otherCount: 20, effects: [])
        #expect(JournalText.summary(few) == "Pas encore assez de soirées pour comparer (3/5).")
        let always = TagImpact(tag: .stress, taggedCount: 30, otherCount: 2, effects: [])
        #expect(JournalText.summary(always) == "Pas encore assez d'autres matins pour comparer.")
        let flat = TagImpact(tag: .nap, taggedCount: 6, otherCount: 20, effects: [effect(.hrv, tagged: 50, other: 50.5, size: 0.1)])
        #expect(JournalText.summary(flat) == "Peu d'effet visible sur tes lendemains.")
        let marked = TagImpact(tag: .alcohol, taggedCount: 6, otherCount: 20, effects: [
            effect(.hrv, tagged: 43, other: 50, size: -1.2), effect(.restingHeartRate, tagged: 60, other: 55, size: 0.8),
            effect(.sleep, tagged: 440, other: 450, size: -0.6), effect(.score, tagged: 69, other: 70, size: -0.1)
        ])
        #expect(JournalText.summary(marked) == "En moyenne le lendemain : VFC 14\u{202F}% plus basse, FC au repos 9\u{202F}% plus haute.")
    }

    @Test func dayRowIsReadAsSentences() {
        var recovery = DailyRecovery(day: today, score: 71.6, category: .normal, isEstimated: false, calibration: .ready,
                                     createdAt: now, updatedAt: now)
        recovery.sdnnMs = 52.4
        recovery.restingHeartRate = 54
        recovery.asleepMinutes = 450
        let session = WorkoutSession(startedAt: now, kind: .strength, source: .pulse, status: .completed, title: "Push",
                                     overallRPE: 8, tonnageKg: 8_000, createdAt: now, updatedAt: now)
        let day = CarnetDay(day: today, recovery: recovery, sessions: [session],
                            journal: JournalEntry(day: today, tags: [.alcohol, .lateMeal], note: "Pot", createdAt: now,
                                                  updatedAt: now))
        #expect(JournalText.dayTitle(today, calendar: calendar) == "Jeudi 19 novembre")
        #expect(JournalText.spokenRow(day, calendar: calendar)
            == "Jeudi 19 novembre. Score 72. VFC 52 ms, FC 54, Sommeil 7 h 30. Push, 8\u{202F}000 kg, RPE 8. "
            + "Soirée : Alcool, Repas tardif. Pot")
    }
}
// swiftlint:enable force_unwrapping

@MainActor
@Test func aRefreshKeepsANoteBeingTyped() async {
    let model = JournalEditorModel(service: service(), day: yesterday)
    await model.load()
    model.note = "En cours"
    await model.load()
    #expect(model.note == "En cours")
}
