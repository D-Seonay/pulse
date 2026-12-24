import Foundation
import PulseDomain

/// The weight as the Weight screen shows it: the trend, the year's measurements and the presence of Apple Health data.
public struct BodyOverview: Sendable, Equatable {
    public var trend: WeightTrend
    /// The last 365 days, most recent first.
    public var measurements: [BodyMeasurement]
    public var hasAppleHealthData: Bool
    /// The target weight, in kilos (`UserProfile.targetWeightKg`); nil without a goal.
    public var targetWeightKg: Double?

    public init(trend: WeightTrend, measurements: [BodyMeasurement], hasAppleHealthData: Bool, targetWeightKg: Double? = nil) {
        self.trend = trend
        self.measurements = measurements
        self.hasAppleHealthData = hasAppleHealthData
        self.targetWeightKg = targetWeightKg
    }

    /// Where the trend stands relative to the goal; nil without a goal or without a trend.
    public var goal: WeightGoal? {
        WeightGoal(targetKg: targetWeightKg, currentKg: trend.current)
    }
}

public enum BodyServiceError: Error, Equatable {
    case invalidWeight
    case notManual
}

/// The weigh-ins entered in Pulse (spec M7 §14). Each add, edit or delete puts `UserProfile.weightKg` back on the trend.
public struct BodyService: Sendable {
    public static let weightRange = 20.0...400.0

    private let measurements: any BodyMeasurementRepository
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(measurements: any BodyMeasurementRepository, profiles: any ProfileRepository, calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.measurements = measurements
        self.profiles = profiles
        self.calendar = calendar
        self.now = now
    }

    public func overview() async throws -> BodyOverview {
        let today = calendar.startOfDay(for: now())
        let start = calendar.date(byAdding: .day, value: -BodyHistory.historyDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let all = try await measurements.measurements(from: start, to: end)
        let newestFirst = all.sorted { lhs, rhs in lhs.date != rhs.date ? lhs.date > rhs.date : lhs.createdAt > rhs.createdAt }
        // An unreadable profile does not hide the weigh-ins: the screen shows them, without a goal.
        let target = (try? await profiles.load())?.targetWeightKg
        return BodyOverview(trend: WeightTrend.make(measurements: all, now: now(), calendar: calendar), measurements: newestFirst,
                            hasAppleHealthData: all.contains { $0.source == .appleHealth }, targetWeightKg: target)
    }

    /// Sets the target weight, in kilos, within weigh-in bounds; `nil` removes the goal. Only writes if the value changes.
    public func setTargetWeight(_ kilograms: Double?) async throws {
        if let kilograms, !Self.weightRange.contains(kilograms) { throw BodyServiceError.invalidWeight }
        let stamp = now()
        try await profiles.update { profile in
            guard profile.targetWeightKg != kilograms else { return }
            profile.targetWeightKg = kilograms
            profile.updatedAt = stamp
        }
    }

    public func addManual(weightKg: Double, date: Date) async throws {
        guard Self.weightRange.contains(weightKg) else { throw BodyServiceError.invalidWeight }
        let stamp = now()
        try await measurements.save(BodyMeasurement(date: date, weightKg: weightKg, source: .manual, createdAt: stamp, updatedAt: stamp))
        try await syncProfile()
    }

    /// A `.manual` measurement only, otherwise `.notManual`.
    public func updateManual(_ measurement: BodyMeasurement) async throws {
        guard measurement.source == .manual else { throw BodyServiceError.notManual }
        guard let weight = measurement.weightKg, Self.weightRange.contains(weight) else { throw BodyServiceError.invalidWeight }
        try await requireManual(id: measurement.id)
        var updated = measurement
        updated.updatedAt = now()
        try await measurements.save(updated)
        try await syncProfile()
    }

    /// A `.manual` measurement only, otherwise `.notManual`.
    public func deleteManual(id: UUID) async throws {
        try await requireManual(id: id)
        try await measurements.delete(id: id)
        try await syncProfile()
    }

    /// The measurement saved under this identifier, if it exists, must be manual: what Apple Health read is not edited.
    private func requireManual(id: UUID) async throws {
        let stored = try await measurements.measurements(from: .distantPast, to: .distantFuture)
        if let existing = stored.first(where: { $0.id == id }), existing.source != .manual {
            throw BodyServiceError.notManual
        }
    }

    private func syncProfile() async throws {
        try await ProfileWeightSync.apply(measurements: measurements, profiles: profiles, now: now(), calendar: calendar)
    }
}
