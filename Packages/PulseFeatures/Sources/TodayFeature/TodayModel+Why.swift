import Foundation
import PulseDomain
import PulseServices

extension TodayModel {
    /// L'allure cible de la course de la carte, que l'écran « Pourquoi » explique ; `nil` hors d'une carte de course.
    var cardPaceTarget: RunPaceTarget? {
        if case .run(let card) = card { card.launch.paceTarget } else { nil }
    }

    /// Pousse l'écran « Pourquoi » : la carte du score, et le raccourci Siri « Voir pourquoi ». Sans effet tant qu'il n'y a pas
    /// de score du jour à expliquer.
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

    /// Referme l'écran « Pourquoi » : un lien du widget ou du contrôle ramène à l'accueil lui-même.
    public func closeWhy() {
        isShowingWhy = false
    }

    /// « Rétablir la séance d'origine » quand la séance ajustée est celle du jour, « Revenir à l'ajustée » sinon ; puis revient
    /// à l'accueil, qui montre la séance choisie.
    func toggleOriginalSessionFromWhy() async {
        await chooseOriginalSession(session?.status == .adjusted)
        isShowingWhy = false
    }
}
