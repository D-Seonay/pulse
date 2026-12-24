import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

struct FitnessAgeTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    private static let now = date(2026, 12, 6)

    /// A measurement `daysAgo` days before `now`.
    private static func sample(_ value: Double, daysAgo: Int) -> TimedSample {
        TimedSample(date: calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now, value: value)
    }

    private func estimate(_ samples: [TimedSample], sex: Sex = .male, birthDate: Date? = nil) -> FitnessAgeEstimate? {
        FitnessAgeCalculator.estimate(samples: samples, sex: sex, birthDate: birthDate, now: Self.now, calendar: Self.calendar)
    }

    // MARK: - Reference curve

    @Test(arguments: [(Sex.male, [47.6, 43.0, 38.8, 33.8, 29.4, 25.8]), (Sex.female, [37.6, 30.9, 27.9, 24.2, 20.7, 18.3])])
    func decadeMidpointsGiveTheirExactAge(sex: Sex, values: [Double]) {
        for (index, value) in values.enumerated() {
            let age = 25 + 10 * index
            #expect(FitnessAge(vo2Max: value, sex: sex) == FitnessAge(years: age))
            #expect(abs(FitnessAgeReference.vo2Max(atAge: Double(age), sex: sex) - value) < 1e-9)
        }
    }

    @Test func betweenTwoMidpointsTheAgeIsInterpolated() {
        // Men, between 25 years (47.6) and 35 years (43.0): 45.3 is halfway, 46.68 is two years from the first.
        #expect(FitnessAge(vo2Max: 45.3, sex: .male).years == 30)
        #expect(FitnessAge(vo2Max: 46.68, sex: .male).years == 27)
        // Women, between 45 years (27.9) and 55 years (24.2): 26.05 is halfway.
        #expect(FitnessAge(vo2Max: 26.05, sex: .female).years == 50)
        #expect(abs(FitnessAgeReference.vo2Max(atAge: 30, sex: .male) - 45.3) < 1e-9)
    }

    @Test func unspecifiedSexUsesTheMeanOfBothCurves() {
        // Averages: 42.6 at 25, 36.95 at 35, 22.05 at 75.
        #expect(FitnessAge(vo2Max: 42.6, sex: .unspecified) == FitnessAge(years: 25))
        #expect(FitnessAge(vo2Max: 36.95, sex: .unspecified) == FitnessAge(years: 35))
        #expect(FitnessAge(vo2Max: 22.05, sex: .unspecified) == FitnessAge(years: 75))
        #expect(abs(FitnessAgeReference.vo2Max(atAge: 30, sex: .unspecified) - (45.3 + 34.25) / 2) < 1e-9)
    }

    @Test func beyondTheEndsTheLastSlopeIsExtendedThenBounded() {
        // Men: 0.46 per year before 25, 0.36 per year after 75.
        #expect(FitnessAge(vo2Max: 48.52, sex: .male) == FitnessAge(years: 23))
        #expect(FitnessAge(vo2Max: 24.72, sex: .male) == FitnessAge(years: 78))
        #expect(FitnessAge(vo2Max: 49.9, sex: .male) == FitnessAge(years: 20, bound: .lower))
        #expect(FitnessAge(vo2Max: 70, sex: .male) == FitnessAge(years: 20, bound: .lower))
        #expect(FitnessAge(vo2Max: 24.0, sex: .male) == FitnessAge(years: 80, bound: .upper))
        #expect(FitnessAge(vo2Max: 5, sex: .male) == FitnessAge(years: 80, bound: .upper))
    }

    @Test(arguments: Sex.allCases)
    func moreVO2MaxNeverGivesAnOlderAge(sex: Sex) {
        var previous = Int.max
        for step in 100...700 {
            let years = FitnessAge(vo2Max: Double(step) / 10, sex: sex).years
            #expect(years <= previous)
            #expect((20...80).contains(years))
            previous = years
        }
    }

    // MARK: - Measurements

    @Test func theMedianOfTheLast90DaysIsKept() throws {
        let odd = try #require(estimate([Self.sample(40, daysAgo: 80), Self.sample(47.6, daysAgo: 10), Self.sample(43, daysAgo: 30)]))
        #expect(odd.vo2Max == 43)
        #expect(odd.age == FitnessAge(years: 35))
        #expect(odd.sampleCount == 3)
        #expect(odd.measuredAt == Self.sample(0, daysAgo: 10).date)

        let even = try #require(estimate([Self.sample(43, daysAgo: 3), Self.sample(47.6, daysAgo: 4)]))
        #expect(abs(even.vo2Max - 45.3) < 1e-9)
        #expect(even.age.years == 30)
    }

    @Test func aMeasureOlderThan90DaysDoesNotCount() {
        #expect(estimate([]) == nil)
        #expect(estimate([Self.sample(43, daysAgo: 91), Self.sample(43, daysAgo: 400)]) == nil)
        #expect(estimate([Self.sample(43, daysAgo: 90)]) == nil)
        #expect(estimate([Self.sample(43, daysAgo: 89)]) != nil)
        // A measurement dated in the future or without a usable value is dropped.
        #expect(estimate([Self.sample(43, daysAgo: -2), Self.sample(0, daysAgo: 2), Self.sample(.nan, daysAgo: 2)]) == nil)
    }

    @Test func theChangeComparesWithThe90DaysBefore() throws {
        // Today 45.3 (30 years); between 90 and 180 days back 43.0 (35 years). Two measurements on each side.
        let recent = [Self.sample(45.3, daysAgo: 5), Self.sample(45.3, daysAgo: 40)]
        let better = try #require(estimate(recent + [Self.sample(43, daysAgo: 100), Self.sample(43, daysAgo: 179)]))
        #expect(better.change == -5)
        // Nothing between 90 and 180 days: no change. A measurement older than 180 days does not count.
        let alone = try #require(estimate(recent + [Self.sample(43, daysAgo: 181), Self.sample(43, daysAgo: 200)]))
        #expect(alone.change == nil)
        let same = try #require(estimate(recent + [Self.sample(45.3, daysAgo: 120), Self.sample(45.3, daysAgo: 130)]))
        #expect(same.change == 0)
        // A bound reached, yesterday or today: the gap has no exact value.
        let bounded = try #require(estimate([Self.sample(60, daysAgo: 5), Self.sample(60, daysAgo: 9), Self.sample(43, daysAgo: 120),
                                             Self.sample(43, daysAgo: 130)]))
        #expect(bounded.change == nil)
    }

    @Test func theChangeNeedsTwoMeasuresOnEachSide() throws {
        let before = [Self.sample(43, daysAgo: 100), Self.sample(43, daysAgo: 150)]
        let oneRecent = try #require(estimate([Self.sample(45.3, daysAgo: 5)] + before))
        #expect(oneRecent.change == nil)
        let oneBefore = try #require(estimate([Self.sample(45.3, daysAgo: 5), Self.sample(45.3, daysAgo: 40), before[0]]))
        #expect(oneBefore.change == nil)
    }

    @Test func theChangeNeedsThirtyDaysBetweenTheLatestMeasures() throws {
        // Two readings at D−89 and D−91 are not « il y a trois mois » from each other.
        let close = try #require(estimate([Self.sample(44, daysAgo: 89), Self.sample(44, daysAgo: 88), Self.sample(44.5, daysAgo: 91),
                                           Self.sample(44.5, daysAgo: 95)]))
        #expect(close.change == nil)
        // 29 days between the last two measurements: nothing; 30 days: the change.
        let short = try #require(estimate([Self.sample(45.3, daysAgo: 62), Self.sample(45.3, daysAgo: 70), Self.sample(43, daysAgo: 91),
                                           Self.sample(43, daysAgo: 95)]))
        #expect(short.change == nil)
        let enough = try #require(estimate([Self.sample(45.3, daysAgo: 61), Self.sample(45.3, daysAgo: 70), Self.sample(43, daysAgo: 91),
                                            Self.sample(43, daysAgo: 95)]))
        #expect(enough.change == -5)
    }

    // MARK: - Chronological age

    @Test func theGapIsFitnessAgeMinusChronologicalAge() throws {
        let younger = try #require(estimate([Self.sample(45.3, daysAgo: 1)], birthDate: Self.date(1992, 3, 14)))
        #expect(younger.chronologicalAge == 34)
        #expect(younger.gap == -4)
        let older = try #require(estimate([Self.sample(43, daysAgo: 1)], birthDate: Self.date(1993, 3, 14)))
        #expect(older.gap == 2)
        // The mean of 34-year-old men: between 47.6 (25 years) and 43.0 (35 years).
        #expect(abs((younger.referenceVO2Max ?? 0) - 43.46) < 1e-9)
    }

    @Test func withoutBirthDateTheAgeStandsAlone() throws {
        let alone = try #require(estimate([Self.sample(45.3, daysAgo: 1)]))
        #expect(alone.age.years == 30)
        #expect(alone.chronologicalAge == nil)
        #expect(alone.gap == nil)
        #expect(alone.referenceVO2Max == nil)
        // A birth date in the future gives no age.
        let future = try #require(estimate([Self.sample(45.3, daysAgo: 1)], birthDate: Self.date(2030, 1, 1)))
        #expect(future.chronologicalAge == nil)
    }

    @Test func theBirthdayAddsAYearThatVeryDay() {
        let calendar = Self.calendar
        #expect(FitnessAgeCalculator.chronologicalAge(birthDate: Self.date(1996, 12, 7), now: Self.now, calendar: calendar) == 29)
        #expect(FitnessAgeCalculator.chronologicalAge(birthDate: Self.date(1996, 12, 6), now: Self.now, calendar: calendar) == 30)
        #expect(FitnessAgeCalculator.chronologicalAge(birthDate: Self.date(1996, 12, 6, hour: 23), now: Self.now, calendar: calendar) == 30)
        #expect(FitnessAgeCalculator.chronologicalAge(birthDate: Self.date(1996, 12, 5), now: Self.now, calendar: calendar) == 30)
    }

    @Test func aPersonBornOnFebruary29AgesOnMarch1InCommonYears() {
        let calendar = Self.calendar
        let birth = Self.date(2004, 2, 29)
        func age(_ year: Int, _ month: Int, _ day: Int) -> Int? {
            FitnessAgeCalculator.chronologicalAge(birthDate: birth, now: Self.date(year, month, day), calendar: calendar)
        }
        // Common year: 21 years until 28 February, 22 years on 1 March.
        #expect(age(2026, 2, 28) == 21)
        #expect(age(2026, 3, 1) == 22)
        // Leap year: the birthday falls on 29 February.
        #expect(age(2028, 2, 28) == 23)
        #expect(age(2028, 2, 29) == 24)
    }

    @Test func aBoundOnlyGivesAGapOnItsOwnSide() throws {
        // « 20 ans ou moins » for a 34-year-old: at least 14 years younger. For a 19-year-old: nothing to say.
        let young = try #require(estimate([Self.sample(60, daysAgo: 1)], birthDate: Self.date(1992, 3, 14)))
        #expect(young.age == FitnessAge(years: 20, bound: .lower))
        #expect(young.gap == -14)
        let teen = try #require(estimate([Self.sample(60, daysAgo: 1)], birthDate: Self.date(2007, 3, 14)))
        #expect(teen.gap == nil)
        let old = try #require(estimate([Self.sample(10, daysAgo: 1)], birthDate: Self.date(1940, 3, 14)))
        #expect(old.age == FitnessAge(years: 80, bound: .upper))
        #expect(old.gap == nil)
    }
}
