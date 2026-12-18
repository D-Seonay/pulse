import Foundation
import PulseDesignSystem
import PulseDomain
import PulseLocaleTesting
import PulseRecoveryEngine
import PulseServices
@testable import StatsFeature
import Testing

/// Les textes, les cartes de partage et les annonces du bilan de l'année, sur les bilans des aperçus (une année entière, et une
/// personne arrivée le 24 novembre).
@MainActor
struct YearReviewTextTests {
    private let calendar = YearReviewPreviewSupport.calendar

    private func review(sinceNovember: Bool = false) throws -> YearReview {
        try #require(YearReviewPreviewSupport.review(sinceNovember: sinceNovember))
    }

    @Test func thePeriodIsHonest() throws {
        let full = try review()
        #expect(YearReviewText.period(full, calendar: calendar) == "depuis le début de l'année")
        let late = try review(sinceNovember: true)
        #expect(late.startsMidYear)
        #expect(YearReviewText.capitalizedPeriod(late, calendar: calendar) == "Depuis le 24 novembre")
        // La série commence la semaine de la première séance : elle part du 24, pas du lundi 23.
        let streak = try #require(late.regularity.bestStreak)
        #expect(YearReviewText.streakRange(streak, review: late, calendar: calendar).hasPrefix("du 24 novembre"))
        let complete = YearReviewSummary(year: 2026, sessions: 142, start: full.start, startsMidYear: false, isComplete: true)
        #expect(YearReviewText.teaser(complete, calendar: calendar) == "142 séances · toute l'année")
        AppLanguage.inEnglish {
            #expect(YearReviewText.teaser(complete, calendar: calendar) == "142 workouts · all year")
            #expect(YearReviewText.title(year: 2026) == "Your 2026")
        }
        #expect(YearReviewText.title(year: 2026) == "Ton année 2026")
    }

    @Test func numbersKeepTheirUnitsSmallAndRounded() {
        #expect(YearReviewText.hours(minutes: 10_990) == "183 h")
        #expect(YearReviewText.hours(minutes: 486) == "8 h 06")
        #expect(YearReviewText.tonnage(kilograms: 850) == "850 kg")
        #expect(YearReviewText.tonnage(kilograms: 412_340) == "412 t")
        #expect(YearReviewText.tonnage(kilograms: 48_250).hasPrefix("48,2"))
        #expect(YearReviewText.distance(meters: 389_000).hasPrefix("389"))
        #expect(YearReviewText.distance(meters: 48_200).hasPrefix("48,2"))
        let gain = YearRecordGain(exercise: .content(id: "back-squat-barbell"), name: "Squat", fromKg: 100, toKg: 117.5)
        #expect(YearReviewText.gainRange(gain) == "100 → 117,5 kg")
        #expect(YearReviewText.gainDelta(gain) == "+17,5 kg")
        let age = YearFitnessAgeChange(then: FitnessAge(years: 31), thenDate: .distantPast, now: FitnessAge(years: 28), nowDate: .now)
        #expect(YearReviewText.fitnessAge(age) == ("31 → 28", "ans"))
        let bounded = YearFitnessAgeChange(then: FitnessAge(years: 22), thenDate: .distantPast,
                                           now: FitnessAge(years: 20, bound: .lower), nowDate: .now)
        #expect(YearReviewText.fitnessAge(bounded).unit.isEmpty)
    }

    @Test func eachPageReadsAsOneSentenceWithItsNumbers() throws {
        let full = try review()
        let intro = YearReviewText.spoken(.intro, review: full, calendar: calendar)
        #expect(intro.contains("\(full.sessions) séances") && intro.contains("Depuis le début de l'année"))
        for page in full.pages {
            #expect(!YearReviewText.spoken(page, review: full, calendar: calendar).isEmpty)
        }
        let records = YearReviewText.spoken(.records, review: full, calendar: calendar)
        #expect(records.contains("records battus") && records.contains("→"))
    }

    /// Same words as the « Régularité » widget and Planning: « d'affilée », never « série », which is also a set.
    @Test func theLongestStreakSaysInARow() throws {
        let full = try review()
        let weeks = YearReviewText.weeks(try #require(full.regularity.bestStreak).weeks)
        let spoken = YearReviewText.spoken(.regularity, review: full, calendar: calendar)
        #expect(spoken.contains("Ton record d'affilée : \(weeks), du "))
        #expect(!spoken.contains("série"))
        #expect(YearReviewText.closingMetrics(full).last == YearReviewText.Line(value: weeks, label: "record d'affilée"))
    }

    @Test func everyShareCardIsSignedAndLinksToTheAppStore() throws {
        for late in [false, true] {
            let review = try review(sinceNovember: late)
            for page in review.pages {
                let card = YearReviewShare.content(page, review: review, calendar: calendar)
                #expect(card.signsSticker)
                #expect(card.eyebrow == "Année 2026")
                #expect(card.caption.hasSuffix(ShareCardContent.appStoreLink))
            }
        }
        let full = try review()
        let closing = YearReviewShare.content(.closing, review: full, calendar: calendar)
        #expect(closing.metrics.count == 4)
        guard case .yearGrid(let weeks, let highlighted) = closing.visual else {
            Issue.record("La page de fin montre la grille de l'année")
            return
        }
        #expect(weeks.count == full.regularity.weeks.count)
        #expect(highlighted.count == full.regularity.bestStreak?.weeks)
        let records = YearReviewShare.content(.records, review: full, calendar: calendar)
        #expect(records.highlights.count == full.records?.gains.count)
        #expect(records.visual == .hero(value: "\(full.records?.beaten ?? 0)", label: "records battus"))
    }

    @Test func upcomingDaysOfTheYearAreATrace() throws {
        let full = try review()
        let levels = YearReviewText.gridLevels(full).joined()
        // Le 9 décembre : les jours du 10 au 31 décembre sont à venir, ceux de 2027 dans la dernière colonne ne sont rien.
        #expect(levels.filter { $0 == -1 }.count == 22)
        #expect(levels.suffix(3).allSatisfy { $0 == nil })
    }

    @Test func aLongYearIsMarkedEachQuarter() throws {
        let full = try review()
        let marks = YearReviewText.quarterMarks(full.regularity.weeks, year: full.year, calendar: calendar)
        #expect(marks.map(\.label) == ["janv.", "avr.", "juil.", "oct."])
        // Chaque repère tombe sous la semaine qui contient le 1er du mois, dans l'ordre de la grille.
        for mark in marks {
            let week = full.regularity.weeks[mark.column]
            #expect(week.contains { calendar.component(.day, from: $0.date) == 1 })
        }
        #expect(marks.map(\.column) == marks.map(\.column).sorted())
        // Une année commencée le 24 novembre est trop courte pour des trimestres : elle garde ses deux bouts.
        let late = try review(sinceNovember: true)
        #expect(late.regularity.weeks.count < YearReviewText.quarterMarksMinimumWeeks)
    }

    @Test func theModelLoadsTheReviewFromItsService() async throws {
        let repositories = YearReviewTestRepositories()
        try await repositories.saveWeekly(count: 6)
        let model = YearReviewModel(service: repositories.service(), year: 2026, calendar: calendar)
        await model.load()
        #expect(model.hasLoaded && !model.failed)
        #expect(model.review?.sessions == 6)
    }

    @Test func theStatsCardFollowsTheService() async {
        let model = await StatsPreviewSupport.model(view: .attendance)
        await model.load()
        #expect(model.yearSummary?.year == 2026)
        #expect(model.yearReviewModel()?.year == 2026)
        var environment = await StatsPreviewSupport.environment()
        environment.yearReview = nil
        let without = StatsModel(environment: environment)
        await without.load()
        #expect(without.yearSummary == nil && without.yearReviewModel() == nil)
    }
}

/// Des dépôts en mémoire pour un service du bilan, sur l'horloge des aperçus (9 décembre 2026).
struct YearReviewTestRepositories {
    let profiles = InMemoryProfileRepository()
    let programs = InMemoryProgramRepository()
    let workouts = InMemoryWorkoutRepository()
    let recoveries = InMemoryRecoveryRepository(calendar: YearReviewPreviewSupport.calendar)
    let userExercises = InMemoryUserExerciseRepository()

    func service() -> YearReviewService {
        YearReviewService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recoveries,
                          userExercises: userExercises, library: .bundled, calendar: YearReviewPreviewSupport.calendar,
                          now: { YearReviewPreviewSupport.now })
    }

    /// Une course chaque samedi de mars, `count` fois.
    func saveWeekly(count: Int) async throws {
        let calendar = YearReviewPreviewSupport.calendar
        let first = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 3, day: 7, hour: 10).date ?? .now
        for index in 0..<count {
            let start = calendar.date(byAdding: .weekOfYear, value: index, to: first) ?? first
            try await workouts.save(WorkoutSession(startedAt: start, kind: .run, source: .appleHealth, status: .completed,
                                                   title: "Course", durationMinutes: 40, distanceMeters: 7_000, createdAt: start,
                                                   updatedAt: start))
        }
    }
}
