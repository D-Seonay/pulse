import Foundation
import PulseDomain

/// Source Apple Santé factice et déterministe : 60 nuits finissant au jour de `now`, selon un `HealthScenario`.
///
/// L'ancre est le jour des données générées, en texte (`"2026-11-02"`) : la même ancre ne ramène rien, une autre ramène tout.
/// Les scénarios à historique complet ont aussi une course de 45 minutes par semaine, jamais le jour même, et une mesure de
/// VO2 max par semaine sur 180 jours.
public struct ScenarioHealthSource: HealthSampleSource, HealthWorkoutSource, HealthBodySource, HealthFitnessSource,
    HealthCycleSource {
    static let nightCount = 60

    /// Le poids et la masse grasse rendus en lecture complète : vide par défaut, un test ou un scénario les remplit.
    public var bodySamples: [BodySignal: [CachedHealthSample]] = [:]
    /// Les mesures de VO2 max, en mL/kg/min : celles du scénario, qu'un test ou un aperçu remplace.
    public var vo2Max: [TimedSample]
    /// Vrai : la lecture de la VO2 max n'a pas encore été demandée (une installation d'avant l'âge de forme).
    public var needsVO2MaxRequest = false
    /// Les jours de règles notés : aucun dans les scénarios, qu'un test ou un aperçu remplit.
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

    /// Une mesure par semaine à 8 h 15, la dernière il y a 3 jours : autour de 46,5 mL/kg/min sur les 90 derniers jours, de
    /// 45,6 sur les 90 d'avant.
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

    /// Sans ancre, ou avec l'ancre d'un autre jour : tous les échantillons commençant à `start` ou après. Avec l'ancre du jour : rien.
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

    // MARK: - Nuits

    /// Les mesures d'une nuit. Les minutes sont comptées depuis minuit du jour de réveil (négatif : la veille).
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

    /// Une course tous les 7 jours, la dernière il y a 3 jours.
    private static func includesRun(_ index: Int, in scenario: HealthScenario) -> Bool {
        switch scenario {
        case .goodNight, .badNight, .missingHRV: index % 7 == 0
        case .noData, .threeNights, .sleepOnly: false
        }
    }

    /// 23 h → 7 h : 480 minutes dont 96 de sommeil profond.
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

    /// `threeNights` : la montre mesure le cœur, le suivi du sommeil est éteint. `sleepOnly` : l'iPhone enregistre la nuit, sans
    /// montre pour le cœur.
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

        /// 7:30 → 8:15, 8 km à 145 bpm de moyenne.
        mutating func addRun(on day: Date) {
            let start = moment(day, 450)
            let uuid = "scenario.run.\(samples[.run, default: []].count)"
            samples[.run, default: []].append(CachedHealthSample(
                kind: .run, start: start, end: moment(day, 495), distanceMeters: 8_000, averageHeartRate: 145, durationMinutes: 45,
                healthKitUUID: uuid, fetchedAt: start))
        }

        /// Les UUID suivent l'ordre de génération de chaque type : `scenario.sdnn.0`, `scenario.sdnn.1`…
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
