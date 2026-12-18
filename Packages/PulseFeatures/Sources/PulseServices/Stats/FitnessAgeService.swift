import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Ce que la carte « Âge de forme » peut dire.
public enum FitnessAgeReading: Sendable, Equatable {
    /// Apple Santé n'a jamais été demandé sur cet appareil (étape passée à l'onboarding) : la demande ouvrira la feuille d'iOS
    /// avec tous les types lus, la carte propose « Connecter Apple Santé ».
    case needsHealthAccess
    /// Apple Santé a déjà été demandé, seule la VO2 max ne l'a jamais été (une installation d'avant l'âge de forme) : la feuille
    /// d'iOS ne montrera qu'elle, la carte propose « Autoriser la VO2 max ».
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
    private let healthWasRequested: @Sendable () async -> Bool
    private let requestAccess: @Sendable () async throws -> Void
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// `requestAccess` : la demande d'accès à Apple Santé de l'app (`HealthAccess.request`), qui porte sur tous les types lus.
    /// Pour qui a déjà répondu aux autres types (`healthWasRequested`, `HealthAccess.wasRequested`), la feuille d'iOS ne montre
    /// que la VO2 max ; sinon elle les montre tous.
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

    /// Ne déclenche jamais la demande d'accès : un type jamais demandé rend `.needsAuthorization` ou `.needsHealthAccess`, sans
    /// lecture.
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

    /// L'âge de forme à chacune de ces dates, chacun sur ses 90 jours d'avant (le bilan de l'année : au début et à la fin de la
    /// période). Une seule lecture d'Apple Santé ; `nil` quand la VO2 max n'a jamais été demandée (rien n'est lu ni demandé) ou
    /// quand la lecture échoue : le bilan saute alors la ligne.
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

    /// « Autoriser la VO2 max » ou « Connecter Apple Santé » : la demande d'accès de l'app. L'appelant relit ensuite la carte.
    public func authorize() async throws {
        try await requestAccess()
    }
}
