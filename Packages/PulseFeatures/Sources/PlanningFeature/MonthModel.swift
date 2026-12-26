import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// What the tap does on a calendar cell.
public enum MonthDayAction: Hashable, Sendable {
    /// Pushes the detail of the session or activity done that day.
    case open(PlanningDestination)
    /// Goes back to the Planning tab, on that day of the « Cette semaine » list.
    case showInWeek(Date)
}

/// The month and streak screen (spec M6 §5, §6): the grid of a month, from the month of the first activity to the month after
/// the current month, and the streak pillar.
@MainActor
@Observable
public final class MonthModel {
    public private(set) var month: Date
    public private(set) var grid: MonthGrid?
    public private(set) var errorMessage: String?
    public let streak: StreakSummary?

    @ObservationIgnored private let environment: PlanningEnvironment
    @ObservationIgnored private let earliest: Date
    @ObservationIgnored private let latest: Date

    public init(environment: PlanningEnvironment, streak: StreakSummary?, historyStart: Date?) {
        self.environment = environment
        self.streak = streak
        let calendar = environment.calendar
        let current = MonthCalendar.monthStart(of: environment.now(), calendar: calendar)
        month = current
        earliest = historyStart.map { min(MonthCalendar.monthStart(of: $0, calendar: calendar), current) } ?? current
        latest = calendar.date(byAdding: .month, value: 1, to: current) ?? current
    }

    public var canGoBack: Bool { month > earliest }

    public var canGoForward: Bool { month < latest }

    public func load() async {
        do {
            grid = try await environment.service.month(month)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire ce mois.", bundle: .module)
        }
    }

    /// Moves to the previous (`-1`) or next (`1`) month, within the bounds, then reads it.
    public func show(offset: Int) async {
        guard let target = environment.calendar.date(byAdding: .month, value: offset, to: month),
              target >= earliest, target <= latest else { return }
        month = target
        await load()
    }

    /// What the cell of a day opens: the strength session done, otherwise the run or ride, like a day of the week;
    /// a planned day of the current week shows in the « Cette semaine » list. `nil` for an empty day, past without a
    /// session, or planned beyond the week: nothing else shows it.
    public func action(for day: MonthDay) -> MonthDayAction? {
        if let destination = PlanningDestination.detail(of: day.sessions.map { ($0.id, $0.kind) }) {
            return .open(destination)
        }
        guard day.planned != nil else { return nil }
        let calendar = environment.calendar
        let weekStart = WeekSchedule.weekStart(of: environment.now(), calendar: calendar)
        guard let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart),
              day.date >= weekStart, day.date < weekEnd else { return nil }
        return .showInWeek(day.date)
    }

    /// True when a cell of the displayed month opens something: the « Touche une case » tip waits for this moment (issue #100).
    public var hasSelectableDay: Bool {
        (grid?.weeks ?? []).joined().contains { $0.isInMonth && action(for: $0) != nil }
    }

    /// « Ouvre la séance », « Ouvre l'activité », « Montre ce jour dans la semaine »: the VoiceOver hint of a tappable cell.
    public func accessibilityHint(of action: MonthDayAction) -> String {
        switch action {
        case .open(.session): String(localized: "Ouvre la séance", bundle: .module)
        case .open(.activity): String(localized: "Ouvre l'activité", bundle: .module)
        case .open(.month): ""
        case .showInWeek: String(localized: "Montre ce jour dans la semaine", bundle: .module)
        }
    }

    /// « novembre 2026 ».
    public var title: String {
        environment.text(of: month) { $0.month(.wide).year() }
    }

    /// « L M M J V S D ».
    public var weekdaySymbols: [String] {
        // The initials of the calendar in the app language: « L M M J V S D », « M T W T F S S » in English.
        [Weekday.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday].map { $0.localizedInitial() }
    }

    /// « 18 ».
    public func number(of day: MonthDay) -> String {
        environment.text(of: day.date) { $0.day() }
    }

    /// « mercredi 18 novembre, musculation faite, record ».
    public func accessibilityText(of day: MonthDay) -> String {
        var parts = [environment.text(of: day.date) { $0.weekday(.wide).day().month(.wide) }]
        if day.isToday { parts.append(String(localized: "aujourd'hui", bundle: .module)) }
        parts += day.done.map(Self.doneText)
        if day.hasActivity { parts.append(String(localized: "autre entraînement", bundle: .module)) }
        switch day.planned {
        case .strength: parts.append(String(localized: "musculation prévue", bundle: .module))
        case .run: parts.append(String(localized: "course prévue", bundle: .module))
        case nil: break
        }
        if day.hasMark { parts.append(String(localized: "deux séances ou record", bundle: .module)) }
        return parts.joined(separator: ", ")
    }

    /// « 3 sur 5 cette semaine ».
    public var currentWeekText: String {
        guard let week = streak?.currentWeek else { return "" }
        return String(localized: "\(week.count) sur \(week.target) cette semaine", bundle: .module)
    }
}

extension MonthModel {
    /// « musculation faite », « activité faite »: a discipline done that day, for VoiceOver.
    nonisolated static func doneText(_ kind: SessionKind) -> String {
        switch kind {
        case .strength: String(localized: "musculation faite", bundle: .module)
        case .run: String(localized: "course faite", bundle: .module)
        case .ride: String(localized: "vélo fait", bundle: .module)
        case .activity: String(localized: "activité faite", bundle: .module)
        }
    }
}
