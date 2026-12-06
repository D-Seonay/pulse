import Foundation
import HealthKit
import PulseDomain

/// La VO2 max, lue à la demande pour l'âge de forme : ni cache ni ancre. Aucune valeur lue n'est journalisée.
extension HealthKitReader: HealthFitnessSource {
    /// `getRequestStatusForAuthorization` dit si la feuille d'iOS s'afficherait pour ce type : vrai pour qui a installé Pulse
    /// avant l'âge de forme. Un état illisible ne propose rien : la lecture dira elle-même ce qu'il en est.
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
