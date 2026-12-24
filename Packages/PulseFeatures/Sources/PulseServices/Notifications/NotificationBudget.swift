import Foundation

/// How many notifications each Pulse type may leave pending (#280). iOS keeps at most 64 per app and ignores the rest
/// without an error or a log: the sum of the budgets stays under `ceiling`, four below the limit, so that a type added
/// later does not silently drop anything (`NotificationBudgetTests` redoes the count).
///
/// The priority order follows `Kind.allCases`: single-identifier notifications, then the morning and evening reminders,
/// then body photos; supplements come last and take what is left under the ceiling. Within a type, beyond the budget, the
/// closest ones stay (`soonest`): the day's reminders before those of the following days.
public enum NotificationBudget {
    /// The iOS limit.
    public static let systemLimit = 64
    /// Pulse's ceiling, with a margin under the iOS limit.
    public static let ceiling = 60

    /// The notification types, from highest to lowest priority.
    public enum Kind: CaseIterable, Sendable {
        /// « Pulse ne peut plus enregistrer », sent right away.
        case storageRefusal
        /// The end of the rest: a single identifier, each rest replaces the previous one.
        case restEnd
        /// The morning score, right away or at the planned time.
        case morningScore
        /// « Course toujours en cours ? ».
        case runForgotten
        /// The check-in without a watch: today and tomorrow.
        case checkIn
        /// Bedtime: the night before between midnight and 3 am, then seven evenings.
        case bedtime
        /// The week recap, repeated every Sunday.
        case weekReview
        /// Body photos, scheduled three due dates ahead.
        case bodyPhoto
        /// Supplements, one per supplement and per due day: what is left under the ceiling.
        case supplements
    }

    public static let storageRefusal = 1
    public static let restEnd = 1
    public static let morningScore = 1
    public static let runForgotten = 1
    public static let checkIn = CheckInReminderRule.horizonDays
    public static let bedtime = BedtimeReminderPlanner.horizonEvenings + 1
    public static let weekReview = 1
    public static let bodyPhoto = BodyPhotoReminderPlanner.count
    /// 42 today: three reminders per day over the 14 days of the horizon.
    public static let supplements = ceiling - (storageRefusal + restEnd + morningScore + runForgotten + checkIn + bedtime + weekReview
        + bodyPhoto)

    public static func budget(for kind: Kind) -> Int {
        switch kind {
        case .storageRefusal: storageRefusal
        case .restEnd: restEnd
        case .morningScore: morningScore
        case .runForgotten: runForgotten
        case .checkIn: checkIn
        case .bedtime: bedtime
        case .weekReview: weekReview
        case .bodyPhoto: bodyPhoto
        case .supplements: supplements
        }
    }

    /// The sum of the budgets: at most `ceiling`.
    public static var total: Int { Kind.allCases.map(budget(for:)).reduce(0, +) }

    /// The `budget(for: kind)` elements that ring the earliest, in chronological order.
    public static func soonest<Element>(_ elements: [Element], for kind: Kind, fireDate: (Element) -> Date) -> [Element] {
        Array(elements.sorted { fireDate($0) < fireDate($1) }.prefix(budget(for: kind)))
    }
}
