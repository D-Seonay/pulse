import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The state of a week review sheet: the requested week, its review once read, and the error of a failed read.
@MainActor
@Observable
public final class WeekReviewModel {
    public let weekStart: Date
    public private(set) var review: WeekReview?
    public private(set) var errorMessage: String?
    /// One more failure: the same error seen again is announced anew.
    public private(set) var failureCount = 0
    /// A read is in progress: « Réessayer » is disabled, a second call restarts nothing (#291).
    public private(set) var isLoading = false

    @ObservationIgnored let service: WeekReviewService
    @ObservationIgnored let calendar: Calendar

    public init(service: WeekReviewService, weekStart: Date, calendar: Calendar) {
        self.service = service
        self.weekStart = WeekSchedule.weekStart(of: weekStart, calendar: calendar)
        self.calendar = calendar
    }

    /// Reads the review; a failed read keeps the last review and reports the error. No effect during a read in progress.
    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            review = try await service.review(weekStart: weekStart)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu préparer ton bilan.", bundle: .module)
            failureCount += 1
        }
    }

    /// The share card of the review; `nil` until it is read.
    public var shareContent: ShareCardContent? {
        review.map { WeekReviewShareCard.content(of: $0, calendar: calendar) }
    }
}

/// The state of the list of past reviews (Stats): the last eight weeks, computed on the fly.
@MainActor
@Observable
public final class WeekReviewListModel {
    public private(set) var reviews: [WeekReview] = []
    public private(set) var hasLoaded = false
    public private(set) var errorMessage: String?
    public private(set) var failureCount = 0

    @ObservationIgnored let service: WeekReviewService
    @ObservationIgnored let calendar: Calendar

    public init(service: WeekReviewService, calendar: Calendar) {
        self.service = service
        self.calendar = calendar
    }

    public func load() async {
        do {
            reviews = try await service.recentReviews()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes bilans.", bundle: .module)
            failureCount += 1
        }
        hasLoaded = true
    }
}

/// The share card of a review: the dates as title, the opening sentence, at most four figures (sessions, tonnage,
/// kilometers, records, then sleep), the named records and the week's muscle map.
enum WeekReviewShareCard {
    static func content(of review: WeekReview, calendar: Calendar) -> ShareCardContent {
        let units = PulseUnits.current
        var metrics: [ShareCardMetric] = []
        let sessions = review.sessionsPlanned > 0 ? "\(review.sessionsDone)/\(review.sessionsPlanned)" : "\(review.sessionsDone)"
        metrics.append(ShareCardMetric(value: sessions, label: String(localized: "Séances", bundle: .module),
                                       caption: StatsText.sessionCount(review.sessionsDone)))
        if review.tonnageKg > 0 {
            let tonnage = units.weightNumber(review.tonnageKg, maxFractionDigits: 0, grouped: true)
            metrics.append(ShareCardMetric(value: tonnage, label: String(localized: "\(units.weightSymbol) soulevés", bundle: .module),
                                           caption: "\(tonnage) \(units.weightSymbol)"))
        }
        if review.runMeters > 0 {
            let distance = units.distanceNumber(meters: review.runMeters, maxFractionDigits: 1)
            metrics.append(ShareCardMetric(value: distance, label: String(localized: "\(units.distanceSymbol) courus", bundle: .module),
                                           caption: "\(distance) \(units.distanceSymbol)"))
        }
        if review.totalRecords > 0 {
            metrics.append(ShareCardMetric(value: "\(review.totalRecords)", label: WeekReviewText.recordsTitle,
                                           caption: WeekReviewText.recordCount(review.totalRecords)))
        }
        if let sleep = review.sleepMinutes {
            let text = StatsText.duration(minutes: sleep)
            metrics.append(ShareCardMetric(value: text, label: WeekReviewText.sleepTitle, caption: text))
        }
        let levels = MuscleIntensity.levels(weights: review.muscleWeights)
        return ShareCardContent(
            eyebrow: WeekReviewText.eyebrow, title: WeekReviewText.title(weekStart: review.weekStart, calendar: calendar),
            subtitle: WeekReviewText.headline(review), metrics: metrics, highlights: WeekReviewText.recordNames(review),
            visual: levels.isEmpty ? .none : .muscles(levels))
    }
}
