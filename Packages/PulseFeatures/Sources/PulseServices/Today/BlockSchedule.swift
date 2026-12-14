import Foundation
import PulseDomain

/// Le bloc du programme actif vu un jour de l'une de ses semaines (#247).
public struct BlockToday: Sendable, Equatable {
    public var week: BlockWeek
    /// Vrai pendant la semaine de décharge prévue rendue normale : une décharge anticipée (ACWR) d'au moins 5 jours a commencé
    /// dans les 10 jours qui la précèdent, on ne décharge pas deux fois (`BlockSchedule.earlyDeloadDone`).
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
    /// Une décharge anticipée commencée moins de 10 jours avant la semaine de décharge prévue la remplace, si elle a assez duré.
    public static let earlyDeloadWindowDays = 10

    /// Les jours de calendrier qu'une décharge anticipée doit durer, du jour d'acceptation à la fin de sa fenêtre
    /// (`Deload.windowEnd`), pour remplacer la semaine de décharge prévue (#274). Une décharge anticipée court jusqu'au dimanche :
    /// acceptée du lundi au mercredi, elle dure 7 à 5 jours et vaut une semaine de décharge ; acceptée le jeudi ou plus tard (4
    /// jours ou moins), elle n'allège que la fin de semaine et la semaine prévue reste une décharge **(choix du constructeur)**.
    public static let minimumEarlyDeloadDays = 5

    /// La semaine du bloc de `now` ; `nil` sans bloc, avant son début, après sa fin ou pour un bloc illisible.
    public static func today(block: TrainingBlock?, profile: UserProfile?, now: Date, calendar: Calendar) -> BlockToday? {
        guard case .running(let week)? = block?.position(on: now, calendar: calendar) else { return nil }
        let skipped = week.phase == .deload && earlyDeloadDone(before: week, profile: profile, calendar: calendar)
        return BlockToday(week: week, plannedDeloadSkipped: skipped)
    }

    /// Vrai si la décharge anticipée acceptée la plus récente a commencé dans les 10 jours qui précèdent `week`, dure au moins
    /// `minimumEarlyDeloadDays` jours et s'est finie avant le lundi de `week`. Acceptée pendant la semaine prévue, elle la double
    /// et ne la remplace pas ; acceptée le dimanche d'avant, elle court jusqu'au dimanche de la semaine prévue et la couvre : la
    /// semaine reste une décharge, pas une semaine normale (les charges suivent la décharge anticipée, `Deload.status`). Tout se
    /// lit sur la date d'acceptation : l'annonce de la semaine rendue normale (`upcomingDeload`) est juste dès l'acceptation.
    public static func earlyDeloadDone(before week: BlockWeek, profile: UserProfile?, calendar: Calendar) -> Bool {
        guard let accepted = profile?.deloadWeekStartedAt,
              let windowStart = calendar.date(byAdding: .day, value: -earlyDeloadWindowDays, to: week.start) else { return false }
        return accepted >= windowStart && accepted < week.start
            && Deload.windowEnd(from: accepted, calendar: calendar) <= week.start
            && earlyDeloadDays(acceptedAt: accepted, calendar: calendar) >= minimumEarlyDeloadDays
    }

    /// Les jours de calendrier d'une décharge anticipée acceptée à `accepted`, jour d'acceptation compris, jusqu'à la fin de sa
    /// fenêtre : 6 un mardi, 3 un vendredi, 8 un dimanche (la fenêtre court jusqu'au dimanche d'après).
    public static func earlyDeloadDays(acceptedAt accepted: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: accepted)
        return calendar.dateComponents([.day], from: start, to: Deload.windowEnd(from: accepted, calendar: calendar)).day ?? 0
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
    /// sauf si une décharge anticipée d'au moins 5 jours l'a précédée de moins de 10 jours ; sinon le refus en cours, ou rien.
    public static func status(profile: UserProfile?, block: TrainingBlock?, now: Date, calendar: Calendar) -> DeloadStatus {
        let anticipated = status(profile: profile, now: now, calendar: calendar)
        if case .active = anticipated { return anticipated }
        if let today = BlockSchedule.today(block: block, profile: profile, now: now, calendar: calendar), today.isPlannedDeload {
            return .planned(since: today.week.start, until: today.week.end)
        }
        return anticipated
    }
}
