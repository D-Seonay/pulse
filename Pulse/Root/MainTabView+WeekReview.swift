import StatsFeature
import SwiftUI

/// The week recap sheet, kept apart to keep `MainTabView` under the allowed length.
extension MainTabView {
    /// The requested recap: the week chosen at Today, otherwise the one that ends (the Sunday reminder, even tapped on
    /// Monday). The sheet keeps the model created at its first appearance.
    @ViewBuilder
    func weekReviewSheet(_ request: WeekReviewRequest) -> some View {
        if let model = request.weekStart.flatMap({ stats.weekReviewModel(weekStart: $0) }) ?? stats.endingWeekReviewModel() {
            WeekReviewScreen(model: model)
        }
    }
}
