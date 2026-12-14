import Foundation
import PulseDomain

public enum SettingsError: Error, Equatable {
    case noProfile
    case invalidHeight
    case invalidIncrement
    case invalidRest
    case invalidDeadline
    case invalidPlates
    case invalidSleepGoal
    case invalidWakeTime
    case invalidBedtimeLead
}

/// Le seul point d'écriture des réglages du profil (spec M7 §15) : normalise, valide, n'écrit que si le profil a changé, puis prévient
/// l'app pour qu'elle replanifie ce qui en dépend (notifications du matin, rappels de compléments, widgets).
public struct SettingsService: Sendable {
    public static let restChoices = [60, 90, 120, 180]
    public static let heightRange = HeightLimits.centimeters
    /// Minutes après minuit : de 6 h à 12 h.
    public static let deadlineRange = 360...720
    /// Heure de réveil habituelle, en minutes après minuit : de 4 h à 12 h, par pas de 5 min.
    public static let wakeRange = 240...720
    public static let wakeStepMinutes = 5
    /// Avance du rappel de coucher sur l'heure de coucher visée, en minutes.
    public static let bedtimeLeadChoices = [15, 30, 45, 60]
    /// Durées d'objectif de sommeil proposées : de 6 h à 10 h par quarts d'heure.
    public static let sleepGoalChoices = Array(stride(from: SleepGoal.range.lowerBound, through: SleepGoal.range.upperBound,
                                                      by: SleepGoal.stepMinutes))

    private let profiles: any ProfileRepository
    private let now: @Sendable () -> Date
    private let onChange: @Sendable (UserProfile, UserProfile) async -> Void
    /// Les mises à jour rapides de l'écran Réglages préviennent l'app dans l'ordre de leurs écritures.
    private let queue = SerialTaskQueue()

    /// `onChange(ancien, nouveau)` part après chaque écriture réussie ; c'est là que l'app replanifie.
    public init(profiles: any ProfileRepository, now: @escaping @Sendable () -> Date,
                onChange: @escaping @Sendable (UserProfile, UserProfile) async -> Void) {
        self.profiles = profiles
        self.now = now
        self.onChange = onChange
    }

    public func load() async throws -> UserProfile {
        guard let profile = try await profiles.load() else { throw SettingsError.noProfile }
        return profile
    }

    /// Applique `change` à une copie du profil, normalise, valide, et n'enregistre (avec `updatedAt = now()`) que si quelque chose a
    /// changé. Une erreur de validation n'écrit rien et n'appelle rien ; un profil inchangé est rendu tel quel. Seuls les champs
    /// modifiés sont validés : une valeur déjà stockée hors limites (une taille lue dans Santé) ne bloque pas un autre réglage.
    /// Chaque appel s'exécute en entier (écriture, `onChange`) avant le suivant ; l'écriture passe par `ProfileRepository.update`,
    /// donc une écriture d'ailleurs (poids, disques, programme actif) n'est ni écrasée ni perdue.
    @discardableResult
    public func update(_ change: @escaping @Sendable (inout UserProfile) -> Void) async throws -> UserProfile {
        try await queue.run {
            let stamp = now()
            let result = try await profiles.update { profile in
                let old = profile
                change(&profile)
                Self.normalize(&profile)
                try Self.validate(profile, against: old)
                if profile == old { return }
                profile.updatedAt = stamp
            }
            guard let result else { throw SettingsError.noProfile }
            if result.didChange {
                await onChange(result.before, result.after)
            }
            return result.after
        }
    }

    /// Prénom rogné (vide : absent), disques positifs triés du plus lourd au plus léger, comme `ActiveSessionService.savePlates`.
    private static func normalize(_ profile: inout UserProfile) {
        if let name = profile.firstName?.trimmingCharacters(in: .whitespacesAndNewlines) {
            profile.firstName = name.isEmpty ? nil : name
        }
        profile.availablePlatesKg = profile.availablePlatesKg.filter { $0 > 0 }.sorted(by: >)
    }

    private static func validate(_ profile: UserProfile, against old: UserProfile) throws {
        if profile.heightCm != old.heightCm, let height = profile.heightCm, !heightRange.contains(height) {
            throw SettingsError.invalidHeight
        }
        if profile.upperIncrementKg != old.upperIncrementKg || profile.lowerIncrementKg != old.lowerIncrementKg {
            guard profile.upperIncrementKg > 0, profile.lowerIncrementKg > 0 else { throw SettingsError.invalidIncrement }
        }
        if profile.defaultRestSeconds != old.defaultRestSeconds, !restChoices.contains(profile.defaultRestSeconds) {
            throw SettingsError.invalidRest
        }
        if profile.morningScoreDeadlineMinutes != old.morningScoreDeadlineMinutes,
           let deadline = profile.morningScoreDeadlineMinutes, !deadlineRange.contains(deadline) {
            throw SettingsError.invalidDeadline
        }
        try validateSleep(profile, against: old)
        let bars = BarType.allCases.map(profile.barWeightKg(for:))
        if bars != BarType.allCases.map(old.barWeightKg(for:)) || profile.availablePlatesKg != old.availablePlatesKg {
            guard bars.allSatisfy({ $0 > 0 }), !profile.availablePlatesKg.isEmpty else { throw SettingsError.invalidPlates }
        }
    }

    private static func validateSleep(_ profile: UserProfile, against old: UserProfile) throws {
        if profile.sleepGoalMinutes != old.sleepGoalMinutes, let goal = profile.sleepGoalMinutes,
           !sleepGoalChoices.contains(goal) {
            throw SettingsError.invalidSleepGoal
        }
        if profile.weekdayWakeMinutes != old.weekdayWakeMinutes, let wake = profile.weekdayWakeMinutes, !isValidWake(wake) {
            throw SettingsError.invalidWakeTime
        }
        if profile.weekendWakeMinutes != old.weekendWakeMinutes, let wake = profile.weekendWakeMinutes, !isValidWake(wake) {
            throw SettingsError.invalidWakeTime
        }
        if profile.bedtimeReminderLeadMinutes != old.bedtimeReminderLeadMinutes,
           let lead = profile.bedtimeReminderLeadMinutes, !bedtimeLeadChoices.contains(lead) {
            throw SettingsError.invalidBedtimeLead
        }
    }

    private static func isValidWake(_ minutes: Int) -> Bool {
        wakeRange.contains(minutes) && minutes % wakeStepMinutes == 0
    }
}
