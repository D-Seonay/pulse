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

/// Un journal dont le premier enregistrement attend `release()`, et qui compte les enregistrements.
private actor GatedJournalRepository: JournalRepository {
    private let base = InMemoryJournalRepository(calendar: calendar)
    private(set) var saves = 0
    private var held: CheckedContinuation<Void, Never>?

    var isHolding: Bool { held != nil }

    func release() {
        held?.resume()
        held = nil
    }

    func entries(from: Date, to: Date) async throws -> [JournalEntry] {
        try await base.entries(from: from, to: to)
    }

    func save(_ entry: JournalEntry) async throws {
        saves += 1
        if saves == 1 { await withCheckedContinuation { held = $0 } }
        try await base.save(entry)
    }
}

/// L'app quitte le premier plan (inactive, puis arrière-plan) pendant que l'écran disparaît : plusieurs fins de saisie pour une
/// même note n'en font qu'un enregistrement (#208).
@MainActor
@Test func committingTheSameNoteTwiceSavesItOnce() async {
    let journal = GatedJournalRepository()
    let model = JournalEditorModel(service: JournalService(journal: journal, recovery: InMemoryRecoveryRepository(calendar: calendar),
                                                           workouts: InMemoryWorkoutRepository(), calendar: calendar, now: { now }),
                                   day: yesterday)
    var calls = 0
    model.onSaved = { calls += 1 }
    await model.load()
    model.note = "Dîner tard"
    let first = Task { await model.commitNote() }
    var polls = 0
    while !(await journal.isHolding), polls < 5_000 {
        polls += 1
        try? await Task.sleep(for: .milliseconds(1))
    }
    await model.commitNote()
    await model.commitNote()
    await journal.release()
    await first.value

    #expect(await journal.saves == 1 && calls == 1)

    model.note = "Dîner tard, couché tôt"
    await model.commitNote()
    #expect(await journal.saves == 2, "Une note changée s'enregistre de nouveau")
}

private func effect(_ metric: TagImpactMetric, tagged: Double, other: Double, size: Double) -> TagImpactEffect {
    TagImpactEffect(metric: metric, taggedMean: tagged, otherMean: other, relativeChange: (tagged - other) / other,
                    effectSize: size, standardError: 0, taggedCount: 6, otherCount: 20)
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
        let few = TagImpact(factor: .journal(.alcohol), taggedCount: 3, otherCount: 20, effects: [])
        #expect(JournalText.summary(few) == "Pas encore assez de soirées pour comparer (3/10).")
        let always = TagImpact(factor: .journal(.stress), taggedCount: 30, otherCount: 2, effects: [])
        #expect(JournalText.summary(always) == "Pas encore assez d'autres matins pour comparer.")
        let flat = TagImpact(factor: .journal(.nap), taggedCount: 12, otherCount: 20,
                             effects: [effect(.hrv, tagged: 50, other: 50.5, size: 0.1)])
        #expect(JournalText.summary(flat) == "Peu d'effet visible sur tes lendemains.")
        let marked = TagImpact(factor: .journal(.alcohol), taggedCount: 12, otherCount: 20, comparison: .loggedEvenings,
                               effects: [
            effect(.hrv, tagged: 43, other: 50, size: -1.2), effect(.restingHeartRate, tagged: 60, other: 55, size: 0.8),
            effect(.sleep, tagged: 440, other: 450, size: -0.6), effect(.score, tagged: 69, other: 70, size: -0.1)
        ])
        #expect(JournalText.summary(marked) == "En moyenne le lendemain : VFC 14\u{202F}% plus basse, FC au repos 9\u{202F}% plus haute.")
    }

    /// Tags still short of evenings share one line instead of one identical sentence each; a tag with enough evenings but too
    /// few other mornings keeps its own row, since its sentence says something else.
    @Test func tagsShortOfEveningsShareOneLine() {
        let alcohol = TagImpact(factor: .journal(.alcohol), taggedCount: 7, otherCount: 20, effects: [])
        let stress = TagImpact(factor: .journal(.stress), taggedCount: 4, otherCount: 20, effects: [])
        let hard = TagImpact(factor: .detected(.hardSession), taggedCount: 1, otherCount: 20, effects: [])
        let always = TagImpact(factor: .journal(.lateScreen), taggedCount: 30, otherCount: 2, effects: [])
        let ready = TagImpact(factor: .journal(.nap), taggedCount: 12, otherCount: 20,
                              effects: [effect(.hrv, tagged: 50, other: 50.5, size: 0.1)])
        let impacts = [alcohol, always, stress, ready, hard]

        #expect(JournalText.comparable(impacts).map(\.id) == [always.id, ready.id])
        #expect(JournalText.shortOfEvenings(impacts)?.replacingOccurrences(of: "\u{00A0}", with: " ")
                    == "Alcool 7/10 · Stress 4/10 · Grosse séance 1/10")
        #expect(JournalText.shortOfEvenings([hard]) == "Grosse\u{00A0}séance\u{00A0}1/10", "An item never wraps inside")
        #expect(JournalText.shortOfEveningsSpoken(impacts)
                    == "Alcool, 7 soirées sur 10. Stress, 4 soirées sur 10. Grosse séance, 1 soirée sur 10.")
        #expect(JournalText.shortOfEvenings([ready]) == nil)
    }

    @Test func theEmptyCarnetGivesTheRealThreshold() {
        #expect(JournalText.howComparisonStarts.contains("après 10 soirées"))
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

    @Test func sessionLineFollowsTheAppUnits() {
        let lift = WorkoutSession(startedAt: now, kind: .strength, source: .pulse, status: .completed, title: "Push",
                                  tonnageKg: 1_000, createdAt: now, updatedAt: now)
        let run = WorkoutSession(startedAt: now, kind: .run, source: .pulse, status: .completed, title: "Course",
                                 distanceMeters: 8_046.72, createdAt: now, updatedAt: now)
        #expect(JournalText.session(run).hasPrefix("Course · 8 km"))
        PulseUnits.$scoped.withValue(PulseUnits(weightUnit: .lb, measurementSystem: .us)) {
            #expect(JournalText.session(lift) == "Push · 2\u{202F}205 lb")
            #expect(JournalText.session(run).hasPrefix("Course · 5 mi"))
        }
    }
}

@MainActor
@Test func aRefreshKeepsANoteBeingTyped() async {
    let model = JournalEditorModel(service: service(), day: yesterday)
    await model.load()
    model.note = "En cours"
    await model.load()
    #expect(model.note == "En cours")
}

@MainActor
@Test func nothingStaysExclusiveInTheEditor() async {
    let model = JournalEditorModel(service: service(), day: yesterday)
    await model.load()
    await model.setTags([.alcohol])
    await model.setTags([.alcohol, .nothing])
    #expect(model.tags == [.nothing])
    await model.setTags([.nothing, .stress])
    #expect(model.tags == [.stress])
}

@Test func detectedTagsAndComparisonAreSpelledOut() {
    let effects = [effect(.hrv, tagged: 43, other: 50, size: -1.2)]
    let detected = TagImpact(factor: .detected(.lateWorkout), taggedCount: 12, otherCount: 20, comparison: .allMornings,
                             effects: effects)
    #expect(JournalText.title(detected.factor) == "Séance tardive")
    #expect(JournalText.count(detected) == "12 soirées, détecté")
    #expect(JournalText.summary(detected) == "En moyenne le lendemain, face à tous les autres matins : VFC 14\u{202F}% plus basse.")
    let alcohol = TagImpact(factor: .journal(.alcohol), taggedCount: 12, otherCount: 20, comparison: .loggedEvenings,
                            effects: effects)
    #expect(JournalText.count(alcohol) == "12 soirées")
    #expect(JournalText.lastEvening(alcohol) == "Hier soir : alcool. En moyenne le lendemain : VFC 14\u{202F}% plus basse (12 soirées).")
    #expect(JournalText.lastEvening(detected)
        == "Hier soir : séance tardive. En moyenne le lendemain : VFC 14\u{202F}% plus basse (12 soirées).")
}

@MainActor
@Test func editingLastEveningRefreshesTheWhySection() async throws {
    // Le modèle de l'accueil relit la section après un enregistrement de la carte : vérifié par le service, qui la calcule.
    let journal = InMemoryJournalRepository(calendar: calendar)
    let recovery = InMemoryRecoveryRepository(calendar: calendar)
    // 45 jours : 11 lendemains d'alcool, un de plus avec hier soir ; il en faut 10 pour comparer (#200).
    for offset in -45...0 {
        let tagged = abs(offset) % 4 == 2
        let day = calendar.date(byAdding: .day, value: offset, to: today)!
        try await recovery.save(DailyRecovery(day: day, score: 70, category: .normal, isEstimated: false,
                                              sdnnMs: tagged ? 40 : 50 + Double(abs(offset) % 3), calibration: .ready,
                                              createdAt: now, updatedAt: now))
        if tagged {
            try await journal.save(JournalEntry(day: calendar.date(byAdding: .day, value: -1, to: day)!, tags: [.alcohol],
                                                createdAt: now, updatedAt: now))
        }
    }
    let journalService = service(journal, recovery: recovery)
    #expect(try await journalService.lastEveningImpacts().isEmpty)
    let editor = JournalEditorModel(service: journalService, day: yesterday)
    await editor.load()
    await editor.setTags([.alcohol])
    #expect(try await journalService.lastEveningImpacts().map(\.factor) == [.journal(.alcohol)])
}
// swiftlint:enable force_unwrapping
