import Foundation
import PulseDomain
import PulseRecoveryEngine

/// What the « Âge de forme » card can say.
public enum FitnessAgeReading: Sendable, Equatable {
    /// Apple Health was never requested on this device (step skipped in onboarding): the request will open the iOS sheet with all the
    /// read types, the card offers « Connecter Apple Santé ».
    case needsHealthAccess
    /// Apple Health was already requested, only VO2 max never was (an install from before the fitness age): the iOS sheet will show
    /// only it, the card offers « Autoriser la VO2 max ».
    case needsAuthorization
    /// No measurement in 90 days: no watch, no outdoor run, or read denied (HealthKit does not tell).
    case noMeasurement
    case estimate(FitnessAgeEstimate)
}

/// Reads the VO2 max of the last 180 days in Apple Health, on demand, and derives the fitness age from it
/// (`FitnessAgeCalculator`). Nothing is stored: no cache, no profile field.
public struct FitnessAgeService: Sendable {
    private let profiles: any ProfileRepository
    private let source: any HealthFitnessSource
    private let healthWasRequested: @Sendable () async -> Bool
    private let requestAccess: @Sendable () async throws -> Void
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// `requestAccess`: the app's Apple Health access request (`HealthAccess.request`), which covers all the read types. For
    /// someone who already answered the other types (`healthWasRequested`, `HealthAccess.wasRequested`), the iOS sheet only shows
    /// VO2 max; otherwise it shows them all.
    public init(profiles: any ProfileRepository, source: any HealthFitnessSource,
                healthWasRequested: @escaping @Sendable () async -> Bool, requestAccess: @escaping @Sendable () async throws -> Void,
                calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.healthWasRequested = healthWasRequested
        self.profiles = profiles
        self.source = source
        self.requestAccess = requestAccess
        self.calendar = calendar
        self.now = now
    }

    /// Never triggers the access request: a type never requested returns `.needsAuthorization` or `.needsHealthAccess`, without a
    /// read.
    public func reading() async throws -> FitnessAgeReading {
        let profile = try await profiles.load()
        guard await !source.needsVO2MaxAuthorization() else {
            return await healthWasRequested() ? .needsAuthorization : .needsHealthAccess
        }
        let now = now()
        let start = calendar.date(byAdding: .day, value: -2 * FitnessAgeCalculator.windowDays, to: now) ?? now
        let samples = try await source.vo2MaxSamples(from: start, to: now)
        let estimate = FitnessAgeCalculator.estimate(samples: samples, sex: profile?.sex ?? .unspecified, birthDate: profile?.birthDate,
                                                     now: now, calendar: calendar)
        return estimate.map(FitnessAgeReading.estimate) ?? .noMeasurement
    }

    /// The VO2 max measures of the last 90 days (the window of the estimate), oldest first; empty without access.
    public func recentSamples() async throws -> [TimedSample] {
        guard await !source.needsVO2MaxAuthorization() else { return [] }
        let now = now()
        let start = calendar.date(byAdding: .day, value: -FitnessAgeCalculator.windowDays, to: now) ?? now
        return try await source.vo2MaxSamples(from: start, to: now).sorted { $0.date < $1.date }
    }

    /// The fitness age at each of these dates, each over its previous 90 days (the year in review: at the start and at the end of the
    /// period). A single Apple Health read; `nil` when VO2 max was never requested (nothing is read or requested) or when the read
    /// fails: the recap then skips the line.
    public func estimates(at dates: [Date]) async -> [FitnessAgeEstimate?]? {
        guard let first = dates.min(), let last = dates.max(), await !source.needsVO2MaxAuthorization(),
              let start = calendar.date(byAdding: .day, value: -FitnessAgeCalculator.windowDays, to: first),
              let samples = try? await source.vo2MaxSamples(from: start, to: last) else { return nil }
        let profile = try? await profiles.load()
        return dates.map { date in
            FitnessAgeCalculator.estimate(samples: samples, sex: profile?.sex ?? .unspecified, birthDate: profile?.birthDate,
                                          now: date, calendar: calendar)
        }
    }

    /// « Autoriser la VO2 max » or « Connecter Apple Santé »: the app's access request. The caller then reloads the card.
    public func authorize() async throws {
        try await requestAccess()
    }
}
