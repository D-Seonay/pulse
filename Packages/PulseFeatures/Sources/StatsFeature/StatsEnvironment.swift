import Foundation
import PulseServices
import TrainFeature

/// Everything the Stats tab needs from outside: the computation of the six views, the environment of the Session tab (for the detail screen
/// of an exercise), the week recaps and the clock.
public struct StatsEnvironment: Sendable {
    public var service: StatsService
    public var train: TrainEnvironment
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// The cached nights, for the Night screen opened from the Sleep card.
    public var nights: NightDetailService
    /// The fitness age of the Biometrics view: the VO2 max from Apple Health, read on demand.
    public var fitnessAge: FitnessAgeService
    /// The week recaps; `nil`: neither the « Bilans de la semaine » row, nor the recap sheet.
    public var weekReviews: WeekReviewService?
    /// The year recap; `nil`: no « Ton année » card at the top of the tab.
    public var yearReview: YearReviewService?

    public init(service: StatsService, train: TrainEnvironment, calendar: Calendar, now: @escaping @Sendable () -> Date,
                nights: NightDetailService, fitnessAge: FitnessAgeService, weekReviews: WeekReviewService? = nil,
                yearReview: YearReviewService? = nil) {
        self.yearReview = yearReview
        self.fitnessAge = fitnessAge
        self.weekReviews = weekReviews
        self.service = service
        self.train = train
        self.calendar = calendar
        self.now = now
        self.nights = nights
    }
}

/// The six views of the Stats tab selector (spec M7 §5, Sessions added after Overload).
public enum StatsView: String, CaseIterable, Sendable, Identifiable {
    case load
    case biometry
    case muscles
    case attendance
    case sessions
    case records

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .load: String(localized: "Charge", bundle: .module)
        case .biometry: String(localized: "Biométrie", bundle: .module)
        case .muscles: String(localized: "Muscles", bundle: .module)
        case .attendance: String(localized: "Assiduité", bundle: .module)
        case .sessions: String(localized: "Séances", bundle: .module)
        case .records: String(localized: "Records", bundle: .module)
        }
    }
}
