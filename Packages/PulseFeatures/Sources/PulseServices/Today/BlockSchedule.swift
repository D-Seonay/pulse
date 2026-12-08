import Foundation
import PulseDomain

/// Le bloc du programme actif vu un jour de l'une de ses semaines (#247).
public struct BlockToday: Sendable, Equatable {
    public var week: BlockWeek
    /// Vrai pendant la semaine de décharge prévue rendue normale : une décharge anticipée (ACWR) a commencé dans les 10 jours
    /// qui la précèdent, on ne décharge pas deux fois.
    public var plannedDeloadSkipped: Bool

    public init(week: BlockWeek, plannedDeloadSkipped: Bool = false) {
        self.week = week
        self.plannedDeloadSkipped = plannedDeloadSkipped
    }

    /// Vrai pendant la semaine de décharge prévue, qui s'applique.
    public var isPlannedDeload: Bool { week.phase == .deload && !plannedDeloadSkipped }

    public var isIntensification: Bool { week.phase == .intensification }
}

/// Les semaines d'un bloc face à la décharge anticipée (#247). L'ordre des consignes d'une séance est fixe :
/// 1. les douleurs en cours écartent ou remplacent des exercices (`PainAdjuster`) ;
/// 2. une décharge en cours, anticipée (ACWR) ou prévue, retire 40 % des séries (`DeloadAdjuster`) ; sinon la semaine
///    d'intensification relève le RPE visé (`BlockAdjuster`) ; l'accumulation n'ajoute rien ;
/// 3. le score du jour ajuste ce qui reste (`SessionAdjuster`) : une fatigue modérée plafonne aussi un RPE relevé.
public enum BlockSchedule {
    /// Une décharge anticipée commencée moins de 10 jours avant la semaine de décharge prévue la remplace.
    public static let earlyDeloadWindowDays = 10

    /// La semaine du bloc de `now` ; `nil` sans bloc, avant son début, après sa fin ou pour un bloc illisible.
    public static func today(block: TrainingBlock?, profile: UserProfile?, now: Date, calendar: Calendar) -> BlockToday? {
        guard case .running(let week)? = block?.position(on: now, calendar: calendar) else { return nil }
        let skipped = week.phase == .deload && earlyDeloadDone(before: week, profile: profile, calendar: calendar)
        return BlockToday(week: week, plannedDeloadSkipped: skipped)
    }

    /// Vrai si la décharge anticipée acceptée la plus récente a commencé dans les 10 jours qui précèdent `week` (exclu son
    /// lundi : acceptée pendant la semaine prévue, elle la double et ne la remplace pas).
    public static func earlyDeloadDone(before week: BlockWeek, profile: UserProfile?, calendar: Calendar) -> Bool {
        guard let accepted = profile?.deloadWeekStartedAt,
              let windowStart = calendar.date(byAdding: .day, value: -earlyDeloadWindowDays, to: week.start) else { return false }
        return accepted >= windowStart && accepted < week.start
    }

    /// La semaine de décharge prévue à annoncer, à venir ou en cours, et si elle sera rendue normale ; `nil` sans bloc en cours
    /// ou à venir.
    public static func upcomingDeload(block: TrainingBlock?, profile: UserProfile?, now: Date,
                                      calendar: Calendar) -> BlockToday? {
        guard let block, let position = block.position(on: now, calendar: calendar), let week = block.deloadWeek(calendar: calendar)
        else { return nil }
        if case .finished = position { return nil }
        return BlockToday(week: week, plannedDeloadSkipped: earlyDeloadDone(before: week, profile: profile, calendar: calendar))
    }
}

extension Deload {
    /// La décharge du jour avec le bloc du programme actif : une décharge anticipée acceptée l'emporte tant que sa fenêtre court ;
    /// sinon la semaine de décharge prévue s'applique d'elle-même, sans proposition (un refus de la proposition n'y change rien),
    /// sauf si une décharge anticipée l'a précédée de moins de 10 jours ; sinon le refus en cours, ou rien.
    public static func status(profile: UserProfile?, block: TrainingBlock?, now: Date, calendar: Calendar) -> DeloadStatus {
        let anticipated = status(profile: profile, now: now, calendar: calendar)
        if case .active = anticipated { return anticipated }
        if let today = BlockSchedule.today(block: block, profile: profile, now: now, calendar: calendar), today.isPlannedDeload {
            return .planned(since: today.week.start, until: today.week.end)
        }
        return anticipated
    }
}
