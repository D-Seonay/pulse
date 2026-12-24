import Foundation
import PulseDomain

/// The mean VO2 max by age and sex, which fitness age compares the person's to.
///
/// Source: FRIEND registry (Kaminsky et al., « Reference Standards for Cardiorespiratory Fitness Measured With Cardiopulmonary
/// Exercise Testing », Mayo Clinic Proceedings, 2015), treadmill tests, United States. Mean VO2 max in mL/kg/min per decade:
///
///     Age      Men      Women
///     20–29    47.6     37.6
///     30–39    43.0     30.9
///     40–49    38.8     27.9
///     50–59    33.8     24.2
///     60–69    29.4     20.7
///     70–79    25.8     18.3
///
/// Each mean is placed at the middle of its decade (25, 35… 75 years); the curve is linear between two midpoints and extends
/// beyond the ends with the slope of the last segment. Sex not specified: the mean of the two curves.
public enum FitnessAgeReference {
    static let midpoints: [Double] = [25, 35, 45, 55, 65, 75]
    static let men: [Double] = [47.6, 43.0, 38.8, 33.8, 29.4, 25.8]
    static let women: [Double] = [37.6, 30.9, 27.9, 24.2, 20.7, 18.3]

    /// The curve values at the decade midpoints.
    static func values(for sex: Sex) -> [Double] {
        switch sex {
        case .male: men
        case .female: women
        case .unspecified: zip(men, women).map { ($0 + $1) / 2 }
        }
    }

    /// The mean VO2 max at this age, in mL/kg/min.
    public static func vo2Max(atAge age: Double, sex: Sex) -> Double {
        let values = values(for: sex)
        let index = segment(containing: age, in: midpoints, ascending: true)
        let slope = (values[index + 1] - values[index]) / (midpoints[index + 1] - midpoints[index])
        return values[index] + (age - midpoints[index]) * slope
    }

    /// The age at which the curve equals this VO2 max, without rounding or bounds.
    public static func age(forVO2Max vo2Max: Double, sex: Sex) -> Double {
        let values = values(for: sex)
        let index = segment(containing: vo2Max, in: values, ascending: false)
        let yearsPerUnit = (midpoints[index + 1] - midpoints[index]) / (values[index + 1] - values[index])
        return midpoints[index] + (vo2Max - values[index]) * yearsPerUnit
    }

    /// The index of the segment `[index, index + 1]` that contains `value`; the first or the last when it is outside the curve.
    private static func segment(containing value: Double, in knots: [Double], ascending: Bool) -> Int {
        let last = knots.count - 2
        for index in 0..<last where ascending ? value < knots[index + 1] : value > knots[index + 1] {
            return index
        }
        return last
    }
}

/// A fitness age: the age at which the mean VO2 max equals the person's, rounded to the year and bounded between 20 and 80.
/// A training marker, not medical advice.
public struct FitnessAge: Sendable, Equatable {
    /// The bound reached: the age is then said as « 20 ans ou moins » or « 80 ans ou plus », with no invented precision.
    public enum Bound: Sendable, Equatable {
        case lower
        case upper
    }

    public static let range = 20...80

    public var years: Int
    public var bound: Bound?

    public init(years: Int, bound: Bound? = nil) {
        self.years = years
        self.bound = bound
    }

    public init(vo2Max: Double, sex: Sex) {
        let exact = FitnessAgeReference.age(forVO2Max: vo2Max, sex: sex)
        let lower = Self.range.lowerBound
        let upper = Self.range.upperBound
        if exact.isNaN || exact >= Double(upper) - 0.5 {
            // An unreadable value cannot happen here (`FitnessAgeCalculator` rules it out); it takes the upper bound.
            self.init(years: upper, bound: .upper)
        } else if exact < Double(lower) + 0.5 {
            self.init(years: lower, bound: .lower)
        } else {
            self.init(years: Int(exact.rounded()))
        }
    }
}

/// A person's fitness age and what explains it.
public struct FitnessAgeEstimate: Sendable, Equatable {
    public var age: FitnessAge
    /// The sex of the reference curve; `.unspecified`: the mean of the two curves.
    public var sex: Sex
    /// The retained VO2 max: the median of the measurements of the last 90 days, in mL/kg/min.
    public var vo2Max: Double
    /// The date of the last retained measurement.
    public var measuredAt: Date
    public var sampleCount: Int
    /// The civil age; `nil` without a birth date.
    public var chronologicalAge: Int?
    /// Fitness age − civil age. `nil` without a birth date, or when the bound reached does not allow saying it (« 20 ans ou
    /// moins » at age 19). With a bound, it is a minimum: « au moins 14 ans de moins ».
    public var gap: Int?
    /// The mean VO2 max of people of their age and sex; `nil` without a birth date.
    public var referenceVO2Max: Double?
    /// Today's fitness age − the one from the previous 90 days; `nil` when the comparison does not hold (fewer than two
    /// measurements on one side, latest measurements less than 30 days apart) or if either age touches a bound.
    public var change: Int?

    public init(age: FitnessAge, sex: Sex, vo2Max: Double, measuredAt: Date, sampleCount: Int, chronologicalAge: Int? = nil,
                gap: Int? = nil, referenceVO2Max: Double? = nil, change: Int? = nil) {
        self.age = age
        self.sex = sex
        self.vo2Max = vo2Max
        self.measuredAt = measuredAt
        self.sampleCount = sampleCount
        self.chronologicalAge = chronologicalAge
        self.gap = gap
        self.referenceVO2Max = referenceVO2Max
        self.change = change
    }
}

/// Computes fitness age from the VO2 max measurements in Apple Health (the Apple Watch writes few: a few per month).
public enum FitnessAgeCalculator {
    /// The window of retained measurements, and the one before it for the change.
    public static let windowDays = 90

    /// `nil` without a usable measurement over the last 90 days.
    public static func estimate(samples: [TimedSample], sex: Sex, birthDate: Date?, now: Date,
                                calendar: Calendar) -> FitnessAgeEstimate? {
        let usable = samples.filter { $0.value.isFinite && $0.value > 0 && $0.date <= now }
        guard let recentStart = calendar.date(byAdding: .day, value: -windowDays, to: now),
              let previousStart = calendar.date(byAdding: .day, value: -2 * windowDays, to: now) else { return nil }
        let recent = usable.filter { $0.date > recentStart }
        guard let vo2Max = median(recent.map(\.value)), let measuredAt = recent.map(\.date).max() else { return nil }
        let age = FitnessAge(vo2Max: vo2Max, sex: sex)

        var estimate = FitnessAgeEstimate(age: age, sex: sex, vo2Max: vo2Max, measuredAt: measuredAt, sampleCount: recent.count)
        if let years = birthDate.flatMap({ chronologicalAge(birthDate: $0, now: now, calendar: calendar) }) {
            estimate.chronologicalAge = years
            estimate.gap = gap(age: age, chronologicalAge: years)
            let range = FitnessAge.range
            estimate.referenceVO2Max = FitnessAgeReference.vo2Max(
                atAge: Double(min(max(years, range.lowerBound), range.upperBound)), sex: sex)
        }
        let previous = usable.filter { $0.date > previousStart && $0.date <= recentStart }
        estimate.change = change(from: previous, to: recent, age: age, sex: sex, calendar: calendar)
        return estimate
    }

    /// The number of measurements needed in each window to give a change, and the minimum gap, in days, between the last
    /// measurement of the old window and the last of the current window.
    public static let changeMinimumSamples = 2
    public static let changeMinimumDays = 30

    /// Today's age − the age from the previous 90 days. `nil` when the comparison does not hold: fewer than two measurements on
    /// one side (0.1 mL/kg/min weighs up to 0.4 year: a single measurement would move the age by rounding alone), less than 30
    /// days between the last measurements of the two windows (two neighboring readings on either side of the limit are not « il y a
    /// trois mois »), or an age that touches a bound.
    private static func change(from previous: [TimedSample], to recent: [TimedSample], age: FitnessAge, sex: Sex,
                               calendar: Calendar) -> Int? {
        guard previous.count >= changeMinimumSamples, recent.count >= changeMinimumSamples,
              let before = median(previous.map(\.value)).map({ FitnessAge(vo2Max: $0, sex: sex) }),
              before.bound == nil, age.bound == nil,
              let lastBefore = previous.map(\.date).max(), let last = recent.map(\.date).max(),
              let earliest = calendar.date(byAdding: .day, value: changeMinimumDays, to: lastBefore), last >= earliest else { return nil }
        return age.years - before.years
    }

    /// The civil age in completed years: it increases on the birthday. A person born on 29 February is one year older on
    /// 1 March in common years (Foundation's calculation would give it on 28 February). `nil` for a birth date in the future.
    public static func chronologicalAge(birthDate: Date, now: Date, calendar: Calendar) -> Int? {
        let birth = calendar.dateComponents([.year, .month, .day], from: birthDate)
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        guard let birthYear = birth.year, let birthMonth = birth.month, let birthDay = birth.day,
              let year = today.year, let month = today.month, let day = today.day else { return nil }
        let hadBirthday = (month, day) >= (birthMonth, birthDay)
        let years = year - birthYear - (hadBirthday ? 0 : 1)
        return years >= 0 ? years : nil
    }

    private static func gap(age: FitnessAge, chronologicalAge: Int) -> Int? {
        let gap = age.years - chronologicalAge
        switch age.bound {
        case nil: return gap
        case .lower: return gap < 0 ? gap : nil
        case .upper: return gap > 0 ? gap : nil
        }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
