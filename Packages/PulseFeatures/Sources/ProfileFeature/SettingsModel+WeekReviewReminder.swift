import Foundation
import PulseServices

// MARK: - Bilan de la semaine

extension SettingsModel {
    /// Allume ou coupe le rappel du bilan de la semaine : l'écran suit tout de suite. L'allumer demande l'autorisation des
    /// notifications si elle n'a pas encore été donnée ; refusée, le lien vers les réglages d'iOS s'affiche.
    func setWeekReviewReminderEnabled(_ enabled: Bool) async {
        guard let reminders = environment.weekReviewReminders else { return }
        weekReviewReminder?.enabled = enabled
        await reminders.setEnabled(enabled)
        weekReviewReminder = reminders.settings
        if enabled { await refreshNotificationStatus() }
    }

    /// L'heure du rappel, le dimanche, en minutes après minuit.
    func setWeekReviewReminderMinutes(_ minutes: Int) async {
        guard let reminders = environment.weekReviewReminders else { return }
        weekReviewReminder?.minutes = minutes
        await reminders.setMinutes(minutes)
        weekReviewReminder = reminders.settings
    }
}
