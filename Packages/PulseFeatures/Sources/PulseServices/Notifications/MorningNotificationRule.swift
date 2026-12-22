import Foundation
import PulseDomain

/// Quand annoncer le score du matin, et avec quel texte.
public enum MorningNotificationRule {
    /// 10 h, en minutes après minuit.
    public static let defaultDeadlineMinutes = 600
    /// Un score sans le sommeil de la nuit est partiel (#199) : la VFC et la FC de repos peuvent arriver avant que la montre ne
    /// livre le sommeil, et la notification gardait alors un chiffre que le score complet corrigeait ensuite. Ce score-là
    /// n'est pas envoyé tout de suite : il est planifié pour une heure avant l'heure plafond (9 h pour un plafond à 10 h), et
    /// remplacé par une notification immédiate dès que le score complet arrive. Sans autre livraison Apple Santé, il sonne donc
    /// quand même, à l'heure planifiée. Rien ne sonne deux fois : une notification en attente remplacée ne sonne pas, et une
    /// fois l'heure planifiée passée, plus rien ne part ce jour-là.
    public static let partialScoreLeadMinutes = 60

    private static let dayStartHour = 4

    /// Ce qu'il faut annoncer, et quand : tout de suite (`fireDate` nul), ou à `fireDate`.
    public struct Announcement: Sendable, Equatable {
        public var message: MorningScoreMessage
        public var fireDate: Date?
    }

    // swiftlint:disable function_parameter_count
    /// Une annonce seulement si le score est mesuré et du jour, la préférence active, l'app pas ouverte depuis 4 h,
    /// pas déjà annoncé aujourd'hui, et `now` avant l'heure plafond.
    /// - Avec le sommeil de la nuit : tout de suite.
    /// - Sans sommeil du tout : planifiée pour `partialScoreLeadMinutes` avant le plafond ; passé cette heure, tout de suite.
    /// - Nuit incomplète (du sommeil enregistré, mais trop peu pour compter, #197) : tout de suite, le sommeil ne viendra pas.
    /// `pendingAt` : l'heure de la notification déjà planifiée pour plus tard ; passée, elle a sonné et plus rien ne part.
    public static func announcement(recovery: DailyRecovery, session: TodaySession, profile: UserProfile, lastOpenedAt: Date?,
                                    lastNotifiedDay: Date?, pendingAt: Date?, now: Date, calendar: Calendar) -> Announcement? {
        guard !recovery.isEstimated, profile.morningScoreNotification,
              calendar.isDate(recovery.day, inSameDayAs: now) else { return nil }
        if let lastNotifiedDay, calendar.isDate(lastNotifiedDay, inSameDayAs: now) { return nil }
        if let pendingAt, calendar.isDate(pendingAt, inSameDayAs: now), pendingAt <= now { return nil }
        // Heures de l'horloge locale, pas des durées depuis minuit : les jours de changement d'heure en dépendent.
        if let lastOpenedAt, let openedSince = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: now),
           lastOpenedAt >= openedSince { return nil }
        let deadlineMinutes = profile.morningScoreDeadlineMinutes ?? defaultDeadlineMinutes
        guard let deadline = calendar.date(bySettingHour: deadlineMinutes / 60, minute: deadlineMinutes % 60, second: 0, of: now),
              now < deadline else { return nil }
        let score = Int(recovery.score.rounded())
        let sentence = "\(score) · \(recovery.category.sentenceName)"
        // During a training break there is no session to lighten.
        let isPaused = profile.trainingBreaks.covering(now, calendar: calendar) != nil
        let body = session.isLightened && !isPaused ? String(localized: "\(sentence), séance allégée", bundle: .module) : sentence
        let message = MorningScoreMessage(title: String(localized: "Ton score du matin est prêt", bundle: .module), body: body)
        // Sans aucun sommeil enregistré, il peut encore arriver : on attend, la notification planifiée pour plus tard.
        let sleepMayStillCome = recovery.missingFactors.contains(.sleep) && recovery.asleepMinutes == nil
        if sleepMayStillCome, let waitUntil = calendar.date(byAdding: .minute, value: -partialScoreLeadMinutes, to: deadline),
           now < waitUntil {
            return Announcement(message: message, fireDate: waitUntil)
        }
        return Announcement(message: message, fireDate: nil)
    }
    // swiftlint:enable function_parameter_count
}
