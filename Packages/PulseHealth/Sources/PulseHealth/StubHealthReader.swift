import Foundation
import PulseDomain

/// Fake `HealthReading` driven by fixed values. If `error` is provided, each method throws it.
public struct StubHealthReader: HealthReading, HealthFitnessSource, HealthCycleSource {
    public var latest: [HealthDataType: HealthSamplePoint]
    public var counts: [HealthDataType: Int]
    public var sdnn: [TimedSample]
    public var restingHeartRate: [TimedSample]
    public var sleep: [SleepInterval]
    /// The VO2 max measurements, in mL/kg/min.
    public var vo2Max: [TimedSample]
    /// True: reading VO2 max has not been requested yet.
    public var needsVO2MaxRequest: Bool
    /// The logged period days.
    public var menstrualFlow: [Date]
    public var error: (any Error)?

    public init(
        latest: [HealthDataType: HealthSamplePoint] = [:],
        counts: [HealthDataType: Int] = [:],
        sdnn: [TimedSample] = [],
        restingHeartRate: [TimedSample] = [],
        sleep: [SleepInterval] = [],
        vo2Max: [TimedSample] = [],
        needsVO2MaxRequest: Bool = false,
        menstrualFlow: [Date] = [],
        error: (any Error)? = nil
    ) {
        self.latest = latest
        self.counts = counts
        self.sdnn = sdnn
        self.restingHeartRate = restingHeartRate
        self.sleep = sleep
        self.vo2Max = vo2Max
        self.needsVO2MaxRequest = needsVO2MaxRequest
        self.menstrualFlow = menstrualFlow
        self.error = error
    }

    public func requestReadAuthorization() async throws {
        try failIfConfigured()
    }

    public func latestSample(of type: HealthDataType) async throws -> HealthSamplePoint? {
        try failIfConfigured()
        return latest[type]
    }

    /// Ignores the bounds: returns `counts[type] ?? 0`.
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

    /// Keeps the intervals whose end is in `[from, to]`.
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

    public func requestMenstrualFlowAuthorization() async throws {
        try failIfConfigured()
    }

    public func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] {
        try failIfConfigured()
        return menstrualFlow.filter { (from...to).contains($0) }
    }

    private func failIfConfigured() throws {
        if let error { throw error }
    }
}
