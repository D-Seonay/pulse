import Foundation
import Observation
import PulseServices

/// The state of the open year review: the requested year, the review once read, and the failure of the read.
@MainActor
@Observable
public final class YearReviewModel {
    public let year: Int
    public private(set) var review: YearReview?
    public private(set) var hasLoaded = false
    public private(set) var failed = false
    /// A read is in progress: « Réessayer » is disabled, a second call restarts nothing (#291).
    public private(set) var isLoading = false

    @ObservationIgnored let service: YearReviewService?
    @ObservationIgnored let calendar: Calendar

    public init(service: YearReviewService, year: Int, calendar: Calendar) {
        self.service = service
        self.year = year
        self.calendar = calendar
    }

    /// An already computed review (previews, renders).
    init(review: YearReview, calendar: Calendar) {
        service = nil
        year = review.year
        self.review = review
        self.calendar = calendar
        hasLoaded = true
    }

    /// No effect during a read in progress.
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
