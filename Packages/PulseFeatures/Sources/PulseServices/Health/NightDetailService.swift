import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The per-stage average of the nights with stages that precede a night (at most `NightDetailService.averagedNights`).
public struct StageAverages: Sendable, Equatable {
    public var deep: Double
    public var core: Double
    public var rem: Double
    public var awake: Double
    public var nights: Int

    public init(deep: Double, core: Double, rem: Double, awake: Double, nights: Int) {
        self.deep = deep
        self.core = core
        self.rem = rem
        self.awake = awake
        self.nights = nights
    }
}

/// A night of the Night screen, and the average to compare it to (nil without a night with stages before it, or without stages itself).
public struct NightDetail: Sendable, Equatable, Identifiable {
    public var night: NightSleep
    public var averages: StageAverages?
    /// The mean deviation of bedtimes over the `BedtimeRegularity.windowNights` days that end at this night, in minutes;
    /// nil under `BedtimeRegularity.minimumNights` nights. Recomputed on every cache read, never saved.
    public var bedtimeRegularityMinutes: Int?
    /// The sleep debt of the 7 nights that end at this night (`SleepDebtWindow`), against the profile's goal of today.
    public var sleepDebtMinutes: Int?

    public var id: Date { night.day }

    public init(night: NightSleep, averages: StageAverages?, bedtimeRegularityMinutes: Int? = nil, sleepDebtMinutes: Int? = nil) {
        self.night = night
        self.averages = averages
        self.bedtimeRegularityMinutes = bedtimeRegularityMinutes
        self.sleepDebtMinutes = sleepDebtMinutes
    }
}

/// The nights of the Night screen, rebuilt from the local cache (sleep spec §6.3). Never reads Apple Health: the day's
/// run keeps the cache up to date.
public struct NightDetailService: Sendable {
    /// The number of nights with stages averaged before each night.
    public static let averagedNights = 14

    private let cache: any HealthSampleCache
    private let profiles: (any ProfileRepository)?
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// `profiles`: where to read the sleep goal; without a repository, the default goal.
    public init(cache: any HealthSampleCache, profiles: (any ProfileRepository)? = nil, calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.cache = cache
        self.profiles = profiles
        self.calendar = calendar
        self.now = now
    }

    /// The nights with sleep whose wake-up falls in the last `NightHistory.historyDays` days, chronological.
    /// A cache read that fails returns an empty list.
    public func nights() async -> [NightDetail] {
        let today = calendar.startOfDay(for: now())
        guard let start = calendar.date(byAdding: .day, value: -(NightHistory.historyDays + 2), to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today),
              let cached = try? await cache.samples(kind: .sleep, from: start, to: end) else { return [] }
        let sleep = CachedSampleMapping.sleepIntervals(cached)
        let builder = NightSleepBuilder(calendar: calendar)
        let nights = (0..<NightHistory.historyDays).compactMap { offset -> NightSleep? in
            guard let day = calendar.date(byAdding: .day, value: offset - (NightHistory.historyDays - 1), to: today) else { return nil }
            return builder.night(for: day, sleep: sleep)
        }
        let goal = await sleepGoalMinutes()
        return nights.indices.map { index in
            NightDetail(night: nights[index], averages: averages(before: index, in: nights),
                        bedtimeRegularityMinutes: regularity(endingAt: index, in: nights),
                        sleepDebtMinutes: SleepDebtWindow.minutes(endingAt: nights[index].day, nights: nights, goalMinutes: goal,
                                                                  calendar: calendar))
        }
    }

    /// The profile's sleep goal, `SleepGoal.defaultMinutes` without a repository or if the read fails. The goal has no
    /// history: each night is compared to it as it is today.
    public func sleepGoalMinutes() async -> Int {
        guard let profiles else { return SleepGoal.defaultMinutes }
        return SleepGoal.minutes(of: try? await profiles.load())
    }

    private func regularity(endingAt index: Int, in nights: [NightSleep]) -> Int? {
        let day = nights[index].day
        guard let first = calendar.date(byAdding: .day, value: -(BedtimeRegularity.windowNights - 1), to: day) else { return nil }
        let window = nights[...index].filter { $0.day >= first }
        return BedtimeRegularity.minutes(fellAsleep: window.map(\.fellAsleep), calendar: calendar)
    }

    private func averages(before index: Int, in nights: [NightSleep]) -> StageAverages? {
        guard nights[index].hasStages else { return nil }
        let previous = nights[..<index].filter(\.hasStages).suffix(Self.averagedNights)
        guard !previous.isEmpty else { return nil }
        let count = Double(previous.count)
        func mean(_ value: (NightSleep) -> Int) -> Double {
            Double(previous.reduce(0) { $0 + value($1) }) / count
        }
        return StageAverages(deep: mean(\.deepMinutes), core: mean(\.coreMinutes), rem: mean(\.remMinutes),
                             awake: mean(\.awakeMinutes), nights: previous.count)
    }
}
