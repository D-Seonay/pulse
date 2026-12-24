import Foundation

/// What the widget and the Lock Screen know about the day: never a raw health value.
public struct WidgetSnapshot: Sendable, Equatable, Codable {
    public var day: Date
    public var score: Int
    public var category: RecoveryCategory
    public var isEstimated: Bool
    public var sessionTitle: String?
    public var isLightened: Bool
    /// « 5 exercices · 12 séries », « Sortie facile · 45 min »: the day's session as it is to be done.
    public var sessionDetail: String?
    /// The streak and the current week (spec M6 §11); nil in a snapshot from before M6b.
    public var streak: WidgetStreak?
    /// The 7 days of the current week, Monday to Sunday.
    public var week: [WidgetDay]?
    public var nextSession: WidgetNextSession?
    /// The acute / chronic load ratio, when the history covers 28 days.
    public var loadRatio: Double?
    /// The figure of the widgets' muscle maps; nil in a snapshot from before this choice (female figure).
    public var muscleMapFigure: MuscleMapFigure?

    public init(day: Date, score: Int, category: RecoveryCategory, isEstimated: Bool, sessionTitle: String?, isLightened: Bool,
                sessionDetail: String? = nil, streak: WidgetStreak? = nil, week: [WidgetDay]? = nil, nextSession: WidgetNextSession? = nil,
                loadRatio: Double? = nil, muscleMapFigure: MuscleMapFigure? = nil) {
        self.day = day
        self.score = score
        self.category = category
        self.isEstimated = isEstimated
        self.sessionTitle = sessionTitle
        self.isLightened = isLightened
        self.sessionDetail = sessionDetail
        self.streak = streak
        self.week = week
        self.nextSession = nextSession
        self.loadRatio = loadRatio
        self.muscleMapFigure = muscleMapFigure
    }
}

/// The widget streak: weeks in a row that were met, sessions of the week and target.
public struct WidgetStreak: Sendable, Equatable, Codable {
    public var weeks: Int
    public var completed: Int
    public var target: Int

    public init(weeks: Int, completed: Int, target: Int) {
        self.weeks = weeks
        self.completed = completed
        self.target = target
    }
}

/// The discipline of a day for the widget.
public enum WidgetDayKind: String, Sendable, Codable {
    case strength
    case run
    case rest
}

/// What a day became, for the widget: the planning does not blame, a missed day is just a past day.
public enum WidgetDayState: String, Sendable, Codable {
    case done
    case missed
    case planned
    case rest
}

/// A day of the current week for the widget.
public struct WidgetDay: Sendable, Equatable, Codable {
    public var date: Date
    public var kind: WidgetDayKind
    public var state: WidgetDayState
    public var isToday: Bool

    public init(date: Date, kind: WidgetDayKind, state: WidgetDayState, isToday: Bool) {
        self.date = date
        self.kind = kind
        self.state = state
        self.isToday = isToday
    }
}

/// The next session planned after today: its title, its day, its discipline and its target.
public struct WidgetNextSession: Sendable, Equatable, Codable {
    public var title: String
    public var date: Date
    public var kind: WidgetDayKind
    /// « 5 exercices · 16 séries », « 45 min »; nil without a target.
    public var detail: String?

    public init(title: String, date: Date, kind: WidgetDayKind, detail: String?) {
        self.title = title
        self.date = date
        self.kind = kind
        self.detail = detail
    }
}
