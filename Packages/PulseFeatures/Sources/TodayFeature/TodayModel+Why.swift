import Foundation
import PulseDomain
import PulseServices

extension TodayModel {
    /// The target pace of the run on the card, which the « Pourquoi » screen explains; `nil` outside a run card.
    var cardPaceTarget: RunPaceTarget? {
        if case .run(let card) = card { card.launch.paceTarget } else { nil }
    }

    /// Pushes the « Pourquoi » screen: the score card, and the Siri shortcut « Voir pourquoi ». No effect while there is no
    /// score for the day to explain.
    public func openWhy() {
        guard why != nil else { return }
        isShowingWhy = true
        environment.analytics.track(.whyScreen)
    }

    /// Reports the day's score as shown once per day and launch; the score itself is never sent.
    func reportScoreViewed(day: Date) {
        if let reported = scoreViewReportedDay, environment.calendar.isDate(reported, inSameDayAs: day) { return }
        scoreViewReportedDay = day
        environment.analytics.track(.recoveryScoreViewed)
    }

    /// Closes the « Pourquoi » screen: a widget or control link brings back to Today itself.
    public func closeWhy() {
        isShowingWhy = false
    }

    /// « Rétablir la séance d'origine » when the adjusted session is today's, « Revenir à l'ajustée » otherwise; then returns
    /// to Today, which shows the chosen session.
    func toggleOriginalSessionFromWhy() async {
        await chooseOriginalSession(session?.status == .adjusted)
        isShowingWhy = false
    }
}
