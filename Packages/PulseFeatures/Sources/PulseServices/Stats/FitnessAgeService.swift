import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Ce que la carte « Âge de forme » peut dire.
public enum FitnessAgeReading: Sendable, Equatable {
    /// La lecture de la VO2 max n'a jamais été demandée sur cet appareil : la carte propose « Autoriser la VO2 max ».
    case needsAuthorization
    /// Aucune mesure sur 90 jours : pas de montre, pas de sortie en extérieur, ou lecture refusée (HealthKit ne le dit pas).
    case noMeasurement
    case estimate(FitnessAgeEstimate)
}

/// Lit la VO2 max des 180 derniers jours dans Apple Santé, à la demande, et en tire l'âge de forme (`FitnessAgeCalculator`).
/// Rien n'est stocké : ni cache, ni champ du profil.
public struct FitnessAgeService: Sendable {
    private let profiles: any ProfileRepository
    private let source: any HealthFitnessSource
    private let requestAccess: @Sendable () async throws -> Void
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// `requestAccess` : la demande d'accès à Apple Santé de l'app (`HealthAccess.request`). Pour qui a déjà répondu aux autres
    /// types, la feuille d'iOS ne montre que la VO2 max.
    public init(profiles: any ProfileRepository, source: any HealthFitnessSource,
                requestAccess: @escaping @Sendable () async throws -> Void, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.profiles = profiles
        self.source = source
        self.requestAccess = requestAccess
        self.calendar = calendar
        self.now = now
    }

    /// Ne déclenche jamais la demande d'accès : un type jamais demandé rend `.needsAuthorization`, sans lecture.
    public func reading() async throws -> FitnessAgeReading {
        let profile = try await profiles.load()
        guard await !source.needsVO2MaxAuthorization() else { return .needsAuthorization }
        let now = now()
        let start = calendar.date(byAdding: .day, value: -2 * FitnessAgeCalculator.windowDays, to: now) ?? now
        let samples = try await source.vo2MaxSamples(from: start, to: now)
        let estimate = FitnessAgeCalculator.estimate(samples: samples, sex: profile?.sex ?? .unspecified, birthDate: profile?.birthDate,
                                                     now: now, calendar: calendar)
        return estimate.map(FitnessAgeReading.estimate) ?? .noMeasurement
    }

    /// « Autoriser la VO2 max » : la demande d'accès de l'app. L'appelant relit ensuite la carte.
    public func authorize() async throws {
        try await requestAccess()
    }
}
