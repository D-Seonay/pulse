import Foundation
import Observation
import PulseServices

/// L'état du bilan de l'année ouvert : l'année demandée, le bilan une fois lu, et l'échec de la lecture.
@MainActor
@Observable
public final class YearReviewModel {
    public let year: Int
    public private(set) var review: YearReview?
    public private(set) var hasLoaded = false
    public private(set) var failed = false

    @ObservationIgnored let service: YearReviewService?
    @ObservationIgnored let calendar: Calendar

    public init(service: YearReviewService, year: Int, calendar: Calendar) {
        self.service = service
        self.year = year
        self.calendar = calendar
    }

    /// Un bilan déjà calculé (aperçus, rendus).
    init(review: YearReview, calendar: Calendar) {
        service = nil
        year = review.year
        self.review = review
        self.calendar = calendar
        hasLoaded = true
    }

    public func load() async {
        guard let service else { return }
        do {
            review = try await service.review(year: year)
            failed = false
        } catch {
            failed = true
        }
        hasLoaded = true
    }
}
