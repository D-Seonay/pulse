import Foundation
import PulseDomain

/// Fake, deterministic Apple Health source: 60 nights ending on the day of `now`, according to a `HealthScenario`.
///
/// The anchor is the day of the generated data, as text (`"2026-11-02"`): the same anchor brings nothing, another brings
/// everything. Scenarios with a full history also have a 45-minute run per week, never on the same day, and a
/// VO2 max measurement per week over 180 days.
public struct ScenarioHealthSource: HealthSampleSource, HealthWorkoutSource, HealthBodySource, HealthFitnessSource,
    HealthCycleSource {
    static let nightCount = 60

    /// The weight and body fat returned on a full read: empty by default, a test or a scenario fills them.
    public var bodySamples: [BodySignal: [CachedHealthSample]] = [:]
    /// The VO2 max measurements, in mL/kg/min: the scenario's, which a test or a preview replaces.
    public var vo2Max: [TimedSample]
    /// True: the VO2 max read has not been requested yet (an install from before fitness age).
    public var needsVO2MaxRequest = false
    /// The period days noted: none in the scenarios, a test or a preview fills them.
    public var menstrualFlow: [Date] = []

    private let samples: [HealthSampleKind: [CachedHealthSample]]
    private let dayAnchor: Data
    private let hints: HealthProfileHints

    public init(scenario: HealthScenario, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        var builder = Builder(calendar: calendar)
        for index in 0..<Self.nightCount where Self.includesNight(index, in: scenario) {
            let day = calendar.date(byAdding: .day, value: index - (Self.nightCount - 1), to: today) ?? today
            let night = index == Self.nightCount - 1 ? Self.todayNight(for: scenario) : Self.historyNight(index)
            builder.add(Self.adapted(night, to: scenario), on: day)
            if Self.includesRun(index, in: scenario) {
                builder.addRun(on: day)
            }
        }
        samples = builder.samples
        dayAnchor = Data(Self.dayText(today, calendar: calendar).utf8)
        hints = scenario == .noData ? HealthProfileHints() : Self.hints(calendar: calendar)
        vo2Max = Self.vo2MaxHistory(for: scenario, today: today, calendar: calendar)
    }

    public func needsVO2MaxAuthorization() async -> Bool {
        needsVO2MaxRequest
    }

    public func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        vo2Max.filter { $0.date >= from && $0.date <= to }
    }

    public func requestMenstrualFlowAuthorization() async throws {}

    public func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] {
        menstrualFlow.filter { $0 >= from && $0 <= to }
    }

    /// One measurement per week at 8:15, the last one 3 days ago: around 46.5 mL/kg/min over the last 90 days, and
    /// 45.6 over the 90 before.
    private static func vo2MaxHistory(for scenario: HealthScenario, today: Date, calendar: Calendar) -> [TimedSample] {
        switch scenario {
        case .noData, .threeNights, .sleepOnly:
            return []
        case .goodNight, .badNight, .missingHRV:
            return stride(from: 178, through: 3, by: -7).enumerated().compactMap { index, daysAgo in
                guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                      let date = calendar.date(byAdding: .minute, value: 495, to: day) else { return nil }
                return TimedSample(date: date, value: (daysAgo < 90 ? 46.5 : 45.6) + 0.2 * Double(index % 3 - 1))
            }
        }
    }

    public func requestAuthorization() async throws {}

    /// Without an anchor, or with the anchor of another day: all samples starting at or after `start`. With the day's anchor: nothing.
    public func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        guard anchor != dayAnchor else {
            return HealthSampleChanges(kind: signal.kind, added: [], deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: false)
        }
        let added = (samples[signal.kind] ?? []).filter { $0.start >= start }
        return HealthSampleChanges(kind: signal.kind, added: added, deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: true)
    }

    public func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        guard anchor != dayAnchor else {
            return HealthSampleChanges(kind: signal.kind, added: [], deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: false)
        }
        let added = (samples[signal.kind] ?? []).filter { $0.start >= start }
        return HealthSampleChanges(kind: signal.kind, added: added, deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: true)
    }

    public func bodyChanges(of signal: BodySignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        guard anchor != dayAnchor else {
            return HealthSampleChanges(kind: signal.kind, added: [], deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: false)
        }
        let added = (bodySamples[signal] ?? []).filter { $0.start >= start }
        return HealthSampleChanges(kind: signal.kind, added: added, deletedHealthKitUUIDs: [], anchor: dayAnchor, isFullRead: true)
    }

    public func profileHints() async throws -> HealthProfileHints {
        hints
    }

    private static func dayText(_ day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: - Nights

    /// The measurements of a night. Minutes are counted from midnight of the wake-up day (negative: the day before).
    struct Night {
        var sdnnMs: Double?
        var restingHeartRate: Double?
        var sleepStartMinute: Int
        var stages: [(stage: SleepStage, minutes: Int)]
    }

    private static let sdnnMinutes = [60, 180, 300]
    private static let restingHeartRateMinute = 450
    private static let wakeMinute = 420

    private static func includesNight(_ index: Int, in scenario: HealthScenario) -> Bool {
        switch scenario {
        case .noData: false
        case .threeNights: index >= nightCount - 3
        case .goodNight, .badNight, .missingHRV, .sleepOnly: true
        }
    }

    /// A run every 7 days, the last one 3 days ago.
    private static func includesRun(_ index: Int, in scenario: HealthScenario) -> Bool {
        switch scenario {
        case .goodNight, .badNight, .missingHRV: index % 7 == 0
        case .noData, .threeNights, .sleepOnly: false
        }
    }

    /// 23:00 → 7:00: 480 minutes including 96 of deep sleep.
    private static let fullNightStages: [(stage: SleepStage, minutes: Int)] = [
        (.core, 90), (.deep, 96), (.core, 114), (.rem, 90), (.core, 90)
    ]

    private static func historyNight(_ index: Int) -> Night {
        Night(sdnnMs: Double(50 + 2 * ((index % 5) - 2)), restingHeartRate: Double(50 + ((index % 3) - 1)),
              sleepStartMinute: wakeMinute - 480, stages: fullNightStages)
    }

    private static func todayNight(for scenario: HealthScenario) -> Night {
        switch scenario {
        case .badNight:
            Night(sdnnMs: 46, restingHeartRate: 55, sleepStartMinute: wakeMinute - 310,
                  stages: [(.core, 100), (.deep, 22), (.core, 120), (.rem, 68)])
        case .missingHRV:
            Night(sdnnMs: nil, restingHeartRate: 48, sleepStartMinute: wakeMinute - 480, stages: fullNightStages)
        case .goodNight, .threeNights, .sleepOnly, .noData:
            Night(sdnnMs: 56, restingHeartRate: 48, sleepStartMinute: wakeMinute - 480, stages: fullNightStages)
        }
    }

    /// `threeNights`: the watch measures the heart, sleep tracking is off. `sleepOnly`: the iPhone records the night, without a
    /// watch for the heart.
    private static func adapted(_ night: Night, to scenario: HealthScenario) -> Night {
        var adapted = night
        switch scenario {
        case .threeNights:
            adapted.stages = []
        case .sleepOnly:
            adapted.sdnnMs = nil
            adapted.restingHeartRate = nil
        case .goodNight, .badNight, .missingHRV, .noData:
            break
        }
        return adapted
    }

    private static func hints(calendar: Calendar) -> HealthProfileHints {
        let birth = calendar.date(from: DateComponents(year: 1998, month: 3, day: 14))
        return HealthProfileHints(sex: .male, birthDate: birth, heightCm: 178, weightKg: 74.5)
    }

    private struct Builder {
        let calendar: Calendar
        var samples: [HealthSampleKind: [CachedHealthSample]] = [:]

        mutating func add(_ night: Night, on day: Date) {
            if let value = night.sdnnMs {
                for minute in ScenarioHealthSource.sdnnMinutes {
                    append(.sdnn, start: moment(day, minute), end: moment(day, minute), value: value)
                }
            }
            if let restingHeartRate = night.restingHeartRate {
                let measuredAt = moment(day, ScenarioHealthSource.restingHeartRateMinute)
                append(.restingHeartRate, start: measuredAt, end: measuredAt, value: restingHeartRate)
            }
            var minute = night.sleepStartMinute
            for (stage, minutes) in night.stages {
                append(.sleep, start: moment(day, minute), end: moment(day, minute + minutes), stage: stage)
                minute += minutes
            }
        }

        /// 7:30 → 8:15, 8 km at 145 bpm average.
        mutating func addRun(on day: Date) {
            let start = moment(day, 450)
            let uuid = "scenario.run.\(samples[.run, default: []].count)"
            samples[.run, default: []].append(CachedHealthSample(
                kind: .run, start: start, end: moment(day, 495), distanceMeters: 8_000, averageHeartRate: 145, durationMinutes: 45,
                healthKitUUID: uuid, fetchedAt: start))
        }

        /// The UUIDs follow the generation order of each type: `scenario.sdnn.0`, `scenario.sdnn.1`...
        private mutating func append(_ kind: HealthSampleKind, start: Date, end: Date, value: Double? = nil, stage: SleepStage? = nil) {
            let uuid = "scenario.\(kind.rawValue).\(samples[kind, default: []].count)"
            samples[kind, default: []].append(CachedHealthSample(
                kind: kind, start: start, end: end, value: value, sleepStage: stage, healthKitUUID: uuid, fetchedAt: end))
        }

        private func moment(_ day: Date, _ minutes: Int) -> Date {
            calendar.date(byAdding: .minute, value: minutes, to: day) ?? day
        }
    }
}
