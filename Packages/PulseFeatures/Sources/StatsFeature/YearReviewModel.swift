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
    /// Une lecture est en cours : « Réessayer » est désactivé, un second appel ne relance rien (#291).
    public private(set) var isLoading = false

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

    /// Sans effet pendant une lecture en cours.
    public func load() async {
        guard let service, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            review = try await service.review(year: year)
            failed = false
        } catch {
            failed = true
        }
        hasLoaded = true
    }
}
