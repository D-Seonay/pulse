import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseLocaleTesting
import PulseServices
@testable import StatsFeature
import Testing

/// Les textes et la carte de partage du bilan de la semaine : une semaine calme se dit sans reproche, une semaine pleine avec
/// ses chiffres ; le tout en français et en anglais.
struct WeekReviewTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    /// Lundi 16 novembre 2026.
    private static let monday = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 11,
                                               day: 16).date ?? .distantPast

    private func review(strength: WeekReviewTally = WeekReviewTally(done: 4, planned: 4),
                        run: WeekReviewTally = WeekReviewTally(done: 1, planned: 1), sets: Int = 76, tonnage: Double = 12_450,
                        meters: Double = 8_000, sleep: Double? = 432, score: StatsComparison? = StatsComparison(value: 74, previous: 70),
                        records: Int = 0, runRecords: [RunBest] = []) -> WeekReview {
        WeekReview(weekStart: Self.monday, isInProgress: false, strength: strength, run: run, workingSets: sets, tonnageKg: tonnage,
                   topGroups: [WeekReviewGroup(group: .legs, sets: 24), WeekReviewGroup(group: .back, sets: 18.5)],
                   muscleWeights: sets > 0 ? [.quads: 12, .lats: 9] : [:], runMeters: meters, sleepMinutes: sleep, sleepGoalMinutes: 480,
                   score: score, records: [], recordCount: records, runRecords: runRecords, nextWeek: nil)
    }

    private var quietWeek: WeekReview {
        review(strength: WeekReviewTally(done: 0, planned: 4), run: WeekReviewTally(done: 0, planned: 1), sets: 0, tonnage: 0,
               meters: 0, sleep: nil, score: nil)
    }

    @Test func titleRunsFromMondayToSunday() {
        #expect(WeekReviewText.title(weekStart: Self.monday, calendar: Self.calendar) == "Du 16 novembre au 22 novembre")
        AppLanguage.inEnglish {
            #expect(WeekReviewText.title(weekStart: Self.monday, calendar: Self.calendar) == "November 16 – November 22")
        }
    }

    /// Une semaine sans séance : un mot doux, jamais le compte de ce qui manque.
    @Test func quietWeekIsKind() {
        let week = quietWeek
        #expect(WeekReviewText.headline(week) == "Une semaine au calme")
        let detail = WeekReviewText.detail(week)
        #expect(detail.hasPrefix("Repos, vacances ou imprévu"))
        #expect(!detail.contains("0"))
        #expect(!detail.localizedCaseInsensitiveContains("manqu"))
        #expect(WeekReviewText.summary(week) == "Semaine calme")
        let lighter = review(strength: WeekReviewTally(done: 1, planned: 4), run: WeekReviewTally(done: 0, planned: 0))
        #expect(WeekReviewText.headline(lighter) == "Une semaine plus légère")
        AppLanguage.inEnglish {
            #expect(WeekReviewText.headline(week) == "A calm week")
            #expect(WeekReviewText.summary(week) == "Calm week")
        }
    }

    @Test func steadyAndFullWeeks() {
        let full = review()
        #expect(WeekReviewText.headline(full) == "Semaine complète")
        let steady = review(strength: WeekReviewTally(done: 2, planned: 4))
        #expect(WeekReviewText.headline(steady) == "Une semaine active")
        #expect(WeekReviewText.detail(steady) == "3 séances sur 5 prévues. Chaque séance compte.")
        let free = review(strength: WeekReviewTally(done: 2, planned: 0), run: WeekReviewTally(done: 0, planned: 0))
        #expect(WeekReviewText.detail(free) == "2 séances cette semaine. Chaque séance compte.")
        AppLanguage.inEnglish {
            #expect(WeekReviewText.detail(steady) == "3 workouts out of 5 planned. Every workout counts.")
        }
    }

    @Test func tallies() {
        #expect(WeekReviewText.tally(WeekReviewTally(done: 3, planned: 4)) == "3 / 4")
        #expect(WeekReviewText.tally(WeekReviewTally(done: 2, planned: 0)) == "2")
        #expect(WeekReviewText.tallySpoken(WeekReviewTally(done: 3, planned: 4)) == "3 sur 4 prévues")
        #expect(WeekReviewText.tallySpoken(WeekReviewTally(done: 1, planned: 0)) == "1 séance")
    }

    @Test func sleepAgainstTheGoal() {
        #expect(WeekReviewText.sleepGoal(480) == "Objectif 8 h")
        #expect(WeekReviewText.sleepGap(average: 432, goal: 480) == "48 min sous ton objectif")
        #expect(WeekReviewText.sleepGap(average: 495, goal: 480) == "15 min au-dessus de ton objectif")
        #expect(WeekReviewText.sleepGap(average: 478, goal: 480) == "Pile ton objectif")
        AppLanguage.inEnglish {
            #expect(WeekReviewText.sleepGap(average: 432, goal: 480) == "48 min under your goal")
        }
    }

    @Test func scoreChangeAgainstThePreviousWeek() {
        #expect(WeekReviewText.scoreChange(4) == "+4 vs semaine préc.")
        #expect(WeekReviewText.scoreChange(-3) == "\u{2212}3 vs semaine préc.")
        #expect(WeekReviewText.scoreChange(nil) == "Pas de score la semaine d'avant")
        #expect(WeekReviewText.scoreChangeSpoken(1) == "1 point de plus que la semaine précédente")
        #expect(WeekReviewText.scoreChangeSpoken(-4) == "4 points de moins que la semaine précédente")
        AppLanguage.inEnglish {
            #expect(WeekReviewText.scoreChangeSpoken(4) == "4 points more than the previous week")
        }
    }

    @Test func summaryOfAPastWeek() {
        #expect(WeekReviewText.summary(review(records: 2)) == "5 séances · 12\u{202F}450 kg · 8,0 km · 2 records")
    }

    @Test func deloadLines() {
        let until = Self.calendar.date(byAdding: .day, value: 14, to: Self.monday) ?? Self.monday
        #expect(WeekReviewText.deload(.planned(until: until), calendar: Self.calendar)
            == "Semaine de décharge : séances allégées jusqu'au 29 novembre.")
        #expect(WeekReviewText.deload(.proposed, calendar: Self.calendar).hasPrefix("Ta charge est élevée"))
    }

    // MARK: - Partage

    @Test func shareCardCarriesTheWeek() {
        let card = WeekReviewShareCard.content(of: review(records: 2, runRecords: [RunBest(distance: .fiveK, seconds: 1_450,
                                                                                            date: Self.monday, isNew: true)]),
                                               calendar: Self.calendar)
        #expect(card.eyebrow == "Bilan de la semaine")
        #expect(card.title == "Du 16 novembre au 22 novembre")
        #expect(card.subtitle == "Semaine complète")
        #expect(card.metrics.map(\.value) == ["5/5", "12\u{202F}450", "8", "3"])
        #expect(card.highlights == ["5 km"])
        if case .muscles(let levels) = card.visual {
            #expect(!levels.isEmpty)
        } else {
            Issue.record("La carte montre les muscles de la semaine")
        }
        #expect(card.fileName == "Pulse - Du 16 novembre au 22 novembre.png")
    }

    @Test func quietShareCardKeepsTheSessionsOnly() {
        let card = WeekReviewShareCard.content(of: quietWeek, calendar: Self.calendar)
        #expect(card.metrics.map(\.value) == ["0/5"])
        #expect(card.visual == .none)
        #expect(card.subtitle == "Une semaine au calme")
    }
}

/// La feuille du bilan : elle lit la semaine demandée, ramenée à son lundi, et prépare sa carte de partage.
@MainActor
struct WeekReviewModelTests {
    nonisolated private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    nonisolated private static let sunday = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 11, day: 22,
                                               hour: 19).date ?? .distantPast

    private func service(profiles: InMemoryProfileRepository = InMemoryProfileRepository()) -> WeekReviewService {
        WeekReviewService(profiles: profiles, programs: InMemoryProgramRepository(), workouts: InMemoryWorkoutRepository(),
                          scheduledDays: InMemoryScheduledDayRepository(calendar: Self.calendar),
                          recoveries: InMemoryRecoveryRepository(calendar: Self.calendar),
                          userExercises: InMemoryUserExerciseRepository(), library: .bundled, calendar: Self.calendar,
                          now: { Self.sunday })
    }

    @Test func loadsTheWeekOfTheGivenDay() async throws {
        let model = WeekReviewModel(service: service(), weekStart: Self.sunday, calendar: Self.calendar)
        #expect(model.shareContent == nil)
        await model.load()
        let review = try #require(model.review)
        #expect(review.weekStart == WeekSchedule.weekStart(of: Self.sunday, calendar: Self.calendar))
        #expect(review.isInProgress)
        #expect(review.tone == .quiet)
        #expect(model.shareContent?.subtitle == "Une semaine au calme")
        #expect(model.errorMessage == nil)
    }
}
