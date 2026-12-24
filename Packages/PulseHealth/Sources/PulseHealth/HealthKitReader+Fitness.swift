import Foundation
import HealthKit
import PulseDomain

/// VO2 max, read on demand for the fitness age: no cache and no anchor. No value read is logged.
extension HealthKitReader: HealthFitnessSource {
    /// `getRequestStatusForAuthorization` says whether the iOS sheet would show for this type: true for anyone who installed
    /// Pulse before the fitness age. An unreadable state offers nothing: the read will say for itself what the situation is.
    public func needsVO2MaxAuthorization() async -> Bool {
        do {
            return try await store.statusForAuthorizationRequest(toShare: [], read: [HKQuantityType(.vo2Max)]) == .shouldRequest
        } catch {
            logger.failure("État de la demande d'accès à la VO2 max illisible", error)
            return false
        }
    }

    public func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        try await quantitySamples(.vo2Max, unit: Self.millilitersPerKilogramMinute, from: from, to: to)
    }
}
