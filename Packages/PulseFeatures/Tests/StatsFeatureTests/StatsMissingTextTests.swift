import Foundation
import PulseDesignSystem
import PulseLocaleTesting
import PulseServices
@testable import StatsFeature
import Testing

/// The sentences that replace empty rows, in French and English: the zero categories under the bars, the months under
/// the attendance grid, and the slices and legend of the load bars.
struct StatsMissingTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private static func date(_ month: Int, _ day: Int) -> Date {
        DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: month, day: day, hour: 12).date
            ?? .distantPast
    }

    /// A seven-day week from the given Monday; the days after `today` are upcoming.
    private static func week(from monday: Date, today: Date = date(12, 31)) -> [AttendanceDay] {
        (0..<7).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: monday) ?? monday
            return AttendanceDay(date: day, level: 0, isFuture: day > today)
        }
    }

    // MARK: Zero categories

    @Test func oneTwoOrThreeSetTypesWithoutASetMakeOneSentence() {
        #expect(StatsText.noSets(types: []) == nil)
        #expect(StatsText.noSets(types: [.warmup]) == "Aucune série d'échauffement.")
        #expect(StatsText.noSets(types: [.warmup, .drop]) == "Aucune série d'échauffement ou dégressive.")
        #expect(StatsText.noSets(types: [.warmup, .drop, .failure]) == "Aucune série d'échauffement, dégressive ou à l'échec.")
        #expect(StatsText.noSets(types: [.working]) == "Aucune série normale.")
        AppLanguage.inEnglish {
            #expect(StatsText.noSets(types: []) == nil)
            #expect(StatsText.noSets(types: [.warmup]) == "No warm-up sets.")
            #expect(StatsText.noSets(types: [.warmup, .drop]) == "No warm-up or drop sets.")
            #expect(StatsText.noSets(types: [.warmup, .drop, .failure]) == "No warm-up, drop, or failure sets.")
        }
    }

    @Test func repZonesWithoutASetMakeOneSentence() {
        #expect(StatsText.noSets(zones: []) == nil)
        #expect(StatsText.noSets(zones: [.high]) == "Aucune série de 13 reps et plus.")
        #expect(StatsText.noSets(zones: [.low, .high]) == "Aucune série de 1 à 5 reps ou 13 reps et plus.")
        #expect(StatsText.noSets(zones: [.low, .medium, .high]) == "Aucune série de 1 à 5 reps, 6 à 12 reps ou 13 reps et plus.")
        AppLanguage.inEnglish {
            #expect(StatsText.noSets(zones: [.high]) == "No sets of 13+ reps.")
            #expect(StatsText.noSets(zones: [.low, .high]) == "No sets of 1 to 5 reps or 13+ reps.")
            #expect(StatsText.noSets(zones: [.low, .medium, .high]) == "No sets of 1 to 5 reps, 6 to 12 reps, or 13+ reps.")
        }
    }

    // MARK: Attendance

    @Test func theUsualHourIsOneLine() {
        #expect(StatsText.usualHourLine(18) == "Début de séance le plus fréquent : 18 h")
        AppLanguage.inEnglish {
            #expect(StatsText.usualHourLine(18) == "Most common workout start: 18:00")
        }
    }

    @Test func aMonthIsWrittenUnderTheWeekWhereItBegins() {
        // Mondays Sept. 21, 28, Oct. 5, 26: October starts on the Thursday of the second, November on the Sunday of the last.
        let weeks = [Self.week(from: Self.date(9, 21)), Self.week(from: Self.date(9, 28)), Self.week(from: Self.date(10, 5)),
                     Self.week(from: Self.date(10, 26))]
        #expect(StatsText.attendanceMonthLabels(weeks: weeks, calendar: Self.calendar) == [nil, "oct.", nil, "nov."])
        AppLanguage.inEnglish {
            #expect(StatsText.attendanceMonthLabels(weeks: weeks, calendar: Self.calendar) == [nil, "Oct", nil, "Nov"])
        }
    }

    @Test func aMonthThatBeginsLaterThisWeekIsNotWrittenYet() {
        // Monday Nov. 30: December 1 is tomorrow.
        let current = Self.week(from: Self.date(11, 30), today: Self.date(11, 30))
        #expect(StatsText.attendanceMonthLabels(weeks: [current], calendar: Self.calendar) == [nil])
        let nextDay = Self.week(from: Self.date(11, 30), today: Self.date(12, 1))
        #expect(StatsText.attendanceMonthLabels(weeks: [nextDay], calendar: Self.calendar) == ["déc."])
    }

    // MARK: Load bars

    @Test func loadBarsStackStrengthRunRideThenActivitiesEachWithItsPattern() {
        let bar = LoadBar(start: Self.date(11, 16), strength: 1_200, run: 300, ride: 0, activity: 120)
        #expect(LoadBarLayers.marks(of: bar) == [LoadBarLayer(discipline: .strength, start: 0, end: 1_200),
                                                LoadBarLayer(discipline: .run, start: 1_200, end: 1_500),
                                                LoadBarLayer(discipline: .ride, start: 1_500, end: 1_500),
                                                LoadBarLayer(discipline: .activity, start: 1_500, end: 1_620)])
        // A discipline without load is not drawn.
        #expect(LoadBarLayers.layers(of: bar).map(\.discipline) == [.strength, .run, .activity])
        #expect(LoadBarLayers.layers(of: LoadBar(start: bar.start, strength: 0, run: 0, ride: 0)).isEmpty)
        // Four distinct patterns, no gray level.
        #expect(LoadDiscipline.allCases.map(\.pattern) == [InkPattern.solid, .dots, .hatch, .outline])
    }

    /// The spoken load summary names the activities only when there are some.
    @Test func loadSummaryNamesTheActivities() {
        let totals = LoadTotals(tonnageKg: 0, runMeters: 0, rideMeters: 0, minutes: 0, sessions: 3, strengthShare: nil,
                                strengthLoad: 5_200, runLoad: 2_650, rideLoad: 0, activityLoad: 360)
        #expect(StatsText.loadSummary(totals: totals, period: .month)
            == "Charge, 30 jours : 8\u{202F}210 en tout, dont musculation 5\u{202F}200, course 2\u{202F}650, vélo 0, activités 360.")
    }

    /// The legend names only the disciplines drawn over the period, in slice order.
    @Test func theLoadLegendListsOnlyTheDisciplinesDrawn() {
        let strengthOnly = [LoadBar(start: Self.date(11, 9), strength: 900, run: 0, ride: 0),
                            LoadBar(start: Self.date(11, 16), strength: 1_200, run: 0, ride: 0)]
        #expect(LoadBarLayers.legend(of: strengthOnly) == [.strength])
        let mixed = [LoadBar(start: Self.date(11, 9), strength: 0, run: 0, ride: 400),
                     LoadBar(start: Self.date(11, 16), strength: 1_200, run: 0, ride: 0)]
        #expect(LoadBarLayers.legend(of: mixed) == [.strength, .ride])
        #expect(LoadBarLayers.legend(of: []).isEmpty)
    }
}
