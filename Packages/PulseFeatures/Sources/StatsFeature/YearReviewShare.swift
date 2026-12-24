import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The share cards of the year review: one per page, drawn by the common share sheet (`ShareCardSheet`), in the first
/// person (the person sharing is the one speaking). Each carries the PULSE mark and « pulserecovery.app »; the shared text
/// ends with the App Store link.
enum YearReviewShare {
    static func content(_ page: YearReviewPage, review: YearReview, calendar: Calendar) -> ShareCardContent {
        let eyebrow = String(localized: "Année \(YearReviewText.year(review.year))", bundle: .module)
        let subtitle = YearReviewText.capitalizedPeriod(review, calendar: calendar)
        func card(_ title: String, metrics: [ShareCardMetric] = [], highlights: [String] = [],
                  visual: ShareCardContent.Visual = .none) -> ShareCardContent {
            ShareCardContent(eyebrow: eyebrow, title: title, subtitle: subtitle, metrics: metrics, highlights: highlights,
                             visual: visual, signsSticker: true)
        }
        switch page {
        case .intro:
            var metrics = [metric(YearReviewText.Line(value: YearReviewText.hours(minutes: review.minutes),
                                                      label: String(localized: "d'entraînement", bundle: .module)))]
            metrics.append(metric(YearReviewText.Line(value: "\(review.regularity.trainedDays)",
                                                      label: String(localized: "jours entraînés", bundle: .module))))
            return card(String(localized: "Mon année avec Pulse", bundle: .module), metrics: metrics,
                        visual: .figure(value: "\(review.sessions)", label: YearReviewText.sessionsWord(review.sessions)))
        case .volume:
            let lines = YearReviewText.volumeLines(review)
            let visual: ShareCardContent.Visual = lines.first.map { .figure(value: $0.value, label: $0.label) } ?? .none
            return card(String(localized: "Mon volume", bundle: .module), metrics: lines.dropFirst().map(metric), visual: visual)
        case .regularity:
            return card(String(localized: "Ma régularité", bundle: .module), metrics: regularityMetrics(review, calendar: calendar),
                        visual: grid(review))
        case .records:
            let records = review.records
            let highlights = (records?.gains ?? []).map { "\($0.name) : \(YearReviewText.gainRange($0))" }
            let count = records?.beaten ?? 0
            return card(String(localized: "Mes records", bundle: .module), highlights: highlights,
                        visual: .hero(value: "\(count)", label: YearReviewText.recordsBeatenWord(count)))
        case .muscles:
            return muscles(review, card: card)
        case .body:
            return body(review, calendar: calendar, card: card)
        case .closing:
            return card(String(localized: "Mon année \(YearReviewText.year(review.year))", bundle: .module),
                        metrics: closingMetrics(review), visual: grid(review))
        }
    }

    private typealias CardMaker = (String, [ShareCardMetric], [String], ShareCardContent.Visual) -> ShareCardContent

    /// The three muscles as figures, and the muscle map.
    private static func muscles(_ review: YearReview, card: CardMaker) -> ShareCardContent {
        let metrics = review.muscles.map { load in
            ShareCardMetric(value: PulseFormat.integer(load.sets, unit: nil), label: load.muscle.localizedName,
                            caption: "\(load.muscle.localizedName) : \(YearReviewText.sets(load.sets))")
        }
        let weights = Dictionary(review.muscles.map { ($0.muscle, $0.sets) }, uniquingKeysWith: { first, _ in first })
        let levels = MuscleIntensity.levels(weights: weights)
        return card(String(localized: "Mes muscles", bundle: .module), metrics, [], levels.isEmpty ? .none : .muscles(levels))
    }

    /// The first measurement in the center, big (« 58 → 53 bpm », « FC repos »), the others as figures.
    private static func body(_ review: YearReview, calendar: Calendar, card: CardMaker) -> ShareCardContent {
        let lines = YearReviewText.bodyLines(review, calendar: calendar)
        let metrics = lines.dropFirst().map { line in
            ShareCardMetric(value: line.value, label: line.unit.isEmpty ? line.name : "\(line.name) · \(line.unit)",
                            caption: "\(line.name) \(line.value) \(line.unit)".trimmingCharacters(in: .whitespaces))
        }
        let visual: ShareCardContent.Visual = lines.first.map {
            .figure(value: "\($0.value) \($0.unit)".trimmingCharacters(in: .whitespaces), label: $0.name)
        } ?? .none
        return card(String(localized: "Mon corps", bundle: .module), Array(metrics), [], visual)
    }

    private static func metric(_ line: YearReviewText.Line) -> ShareCardMetric {
        ShareCardMetric(value: line.value, label: line.label)
    }

    private static func grid(_ review: YearReview) -> ShareCardContent.Visual {
        .yearGrid(weeks: YearReviewText.gridLevels(review), highlighted: YearReviewText.streakColumns(review.regularity))
    }

    private static func regularityMetrics(_ review: YearReview, calendar: Calendar) -> [ShareCardMetric] {
        var metrics: [ShareCardMetric] = []
        let regularity = review.regularity
        if let streak = regularity.bestStreak { metrics.append(streakMetric(streak)) }
        if let month = regularity.bestMonth {
            let name = YearReviewText.month(month.month, calendar: calendar)
            let label = month.trainedDays == 1 ? String(localized: "jour en \(name)", bundle: .module)
                : String(localized: "jours en \(name)", bundle: .module)
            metrics.append(ShareCardMetric(value: "\(month.trainedDays)", label: label))
        }
        metrics.append(ShareCardMetric(value: "\(regularity.trainedDays)", label: String(localized: "jours entraînés", bundle: .module)))
        return metrics
    }

    /// « 6 » and « semaines d'affilée »: the number alone in large type, to fit in a column of the card.
    private static func streakMetric(_ streak: BestStreak) -> ShareCardMetric {
        let label = streak.weeks == 1 ? String(localized: "semaine d'affilée", bundle: .module)
            : String(localized: "semaines d'affilée", bundle: .module)
        return ShareCardMetric(value: "\(streak.weeks)", label: label)
    }

    /// The figures of the closing page, the best streak written like `streakMetric`.
    private static func closingMetrics(_ review: YearReview) -> [ShareCardMetric] {
        var metrics = YearReviewText.closingMetrics(review).map(metric)
        if let streak = review.regularity.bestStreak, !metrics.isEmpty {
            metrics[metrics.count - 1] = streakMetric(streak)
        }
        return metrics
    }
}
