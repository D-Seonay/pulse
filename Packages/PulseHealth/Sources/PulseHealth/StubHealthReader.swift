import Foundation
import PulseDomain

/// Doublure de `HealthReading` pilotée par des valeurs fixes. Si `error` est fourni, chaque méthode le lance.
public struct StubHealthReader: HealthReading, HealthFitnessSource {
    public var latest: [HealthDataType: HealthSamplePoint]
    public var counts: [HealthDataType: Int]
    public var sdnn: [TimedSample]
    public var restingHeartRate: [TimedSample]
    public var sleep: [SleepInterval]
    /// Les mesures de VO2 max, en mL/kg/min.
    public var vo2Max: [TimedSample]
    /// Vrai : la lecture de la VO2 max n'a pas encore été demandée.
    public var needsVO2MaxRequest: Bool
    public var error: (any Error)?

    public init(
        latest: [HealthDataType: HealthSamplePoint] = [:],
        counts: [HealthDataType: Int] = [:],
        sdnn: [TimedSample] = [],
        restingHeartRate: [TimedSample] = [],
        sleep: [SleepInterval] = [],
        vo2Max: [TimedSample] = [],
        needsVO2MaxRequest: Bool = false,
        error: (any Error)? = nil
    ) {
        self.latest = latest
        self.counts = counts
        self.sdnn = sdnn
        self.restingHeartRate = restingHeartRate
        self.sleep = sleep
        self.vo2Max = vo2Max
        self.needsVO2MaxRequest = needsVO2MaxRequest
        self.error = error
    }

    public func requestReadAuthorization() async throws {
        try failIfConfigured()
    }

    public func latestSample(of type: HealthDataType) async throws -> HealthSamplePoint? {
        try failIfConfigured()
        return latest[type]
    }

    /// Ignore les bornes : retourne `counts[type] ?? 0`.
    public func sampleCount(of type: HealthDataType, from: Date, to: Date) async throws -> Int {
        try failIfConfigured()
        return counts[type] ?? 0
    }

    public func sdnnSamples(from: Date, to: Date) async throws -> [TimedSample] {
        try failIfConfigured()
        return sdnn.filter { (from...to).contains($0.date) }
    }

    public func restingHeartRateSamples(from: Date, to: Date) async throws -> [TimedSample] {
        try failIfConfigured()
        return restingHeartRate.filter { (from...to).contains($0.date) }
    }

    /// Retient les intervalles dont la fin est dans `[from, to]`.
    public func sleepIntervals(from: Date, to: Date) async throws -> [SleepInterval] {
        try failIfConfigured()
        return sleep.filter { (from...to).contains($0.end) }
    }

    public func needsVO2MaxAuthorization() async -> Bool {
        needsVO2MaxRequest
    }

    public func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        try failIfConfigured()
        return vo2Max.filter { (from...to).contains($0.date) }
    }

    private func failIfConfigured() throws {
        if let error { throw error }
    }
}
