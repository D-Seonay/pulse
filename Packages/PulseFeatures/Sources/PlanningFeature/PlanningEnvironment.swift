import Foundation
import PulseDomain
import PulseServices
import TrainFeature

/// Everything the Planning tab needs from outside: the dated week, the environment of the Session tab (for the detail
/// of a session), the routes of Pulse runs and the clock.
public struct PlanningEnvironment: Sendable {
    public var service: PlanningService
    public var train: TrainEnvironment
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// The routes of the runs made with Pulse, for the « Tracé » section of the detail; `nil`, the detail shows none.
    public var tracks: (any RunTrackRepository)?

    public init(service: PlanningService, train: TrainEnvironment, calendar: Calendar, now: @escaping @Sendable () -> Date,
                tracks: (any RunTrackRepository)? = nil) {
        self.service = service
        self.train = train
        self.calendar = calendar
        self.now = now
        self.tracks = tracks
    }

    /// `date` in the app language (`PulseLocale`), in the calendar of the environment.
    func text(of date: Date, fields: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current, calendar: calendar,
                                     timeZone: calendar.timeZone)
        return date.formatted(fields(style))
    }
}

/// A screen pushed from the Planning tab.
public enum PlanningDestination: Hashable, Sendable {
    /// The detail of a strength session.
    case session(UUID)
    /// The detail of a run or a ride read from Apple Health, or of an activity logged by hand.
    case activity(UUID)
    /// The month and the streak.
    case month
}

extension PlanningDestination {
    /// The detail a day opens: the last strength session, otherwise the last run, ride or activity; `nil`
    /// without a session. `sessions` goes from oldest to newest.
    static func detail(of sessions: [(id: UUID, kind: SessionKind)]) -> PlanningDestination? {
        if let strength = sessions.last(where: { $0.kind == .strength }) { return .session(strength.id) }
        return sessions.last.map { .activity($0.id) }
    }
}
