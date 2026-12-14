import StatsFeature
import SwiftUI

/// La feuille du bilan de la semaine, rangée à part pour garder `MainTabView` sous la longueur permise.
extension MainTabView {
    /// Le bilan demandé : la semaine choisie à l'accueil, sinon celle qui se termine (le rappel du dimanche, même touché lundi).
    /// La feuille garde le modèle créé à sa première apparition.
    @ViewBuilder
    func weekReviewSheet(_ request: WeekReviewRequest) -> some View {
        if let model = request.weekStart.flatMap({ stats.weekReviewModel(weekStart: $0) }) ?? stats.endingWeekReviewModel() {
            WeekReviewScreen(model: model)
        }
    }
}
