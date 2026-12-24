import Foundation
import PulseContent
import PulseDomain

/// What the Streak, Week and Next session widgets read from the dated week (spec M6 §11).
public struct WidgetPlanning: Sendable, Equatable {
    public var streak: WidgetStreak
    public var week: [WidgetDay]
    public var nextSession: WidgetNextSession?
    public var loadRatio: Double?

    public init(streak: WidgetStreak, week: [WidgetDay], nextSession: WidgetNextSession?, loadRatio: Double?) {
        self.streak = streak
        self.week = week
        self.nextSession = nextSession
        self.loadRatio = loadRatio
    }

    /// The next session is searched in the 7 days after today: in the dated week, then in the template week.
    public static func make(overview: PlanningOverview, loadRatio: Double?, now: Date, calendar: Calendar) -> WidgetPlanning {
        let current = overview.streak.currentWeek
        let streak = WidgetStreak(weeks: overview.streak.streak, completed: current?.count ?? 0,
                                  target: current?.target ?? WeekStreak.target(program: overview.program, profile: overview.profile))
        let week = overview.days.map { day in
            // A paused day reads as a rest day: the widget has no word for a break.
            WidgetDay(date: day.date, kind: day.state == .paused ? .rest : kind(of: day.routine), state: state(of: day.state),
                      isToday: day.isToday)
        }
        return WidgetPlanning(streak: streak, week: week, nextSession: nextSession(overview: overview, now: now, calendar: calendar),
                              loadRatio: loadRatio)
    }

    private static func nextSession(overview: PlanningOverview, now: Date, calendar: Calendar) -> WidgetNextSession? {
        guard let program = overview.program else { return nil }
        let today = calendar.startOfDay(for: now)
        let breaks = overview.profile?.trainingBreaks ?? []
        for offset in 1...Weekday.allCases.count {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today),
                  breaks.covering(date, calendar: calendar) == nil else { continue }
            let routine = overview.days.first { calendar.isDate($0.date, inSameDayAs: date) }.map(\.routine)
                ?? TodayPlanner.routineDay(of: program, on: Weekday(date: date, calendar: calendar))
            if let routine {
                return WidgetNextSession(title: routine.name, date: date, kind: kind(of: routine), detail: detail(of: routine))
            }
        }
        return nil
    }

    static func kind(of routine: RoutineDay?) -> WidgetDayKind {
        switch routine?.kind {
        case .strength: .strength
        case .run: .run
        case nil: .rest
        }
    }

    static func state(of state: PlanningDayState) -> WidgetDayState {
        switch state {
        case .done: .done
        case .missed: .missed
        case .planned: .planned
        case .rest, .mandatoryRest, .caughtUp, .paused: .rest
        }
    }

    /// « 5 exercices · 16 séries », « 1 exercice · 1 série »: singular up to 1. The widgets say it without the middle dot
    /// (`WidgetPlanningText.spokenDetail`).
    static func strengthDetail(exercises: Int, sets: Int) -> String {
        let exercisesText = exercises <= 1 ? String(localized: "\(exercises) exercice", bundle: .module)
            : String(localized: "\(exercises) exercices", bundle: .module)
        let setsText = sets <= 1 ? String(localized: "\(sets) série", bundle: .module)
            : String(localized: "\(sets) séries", bundle: .module)
        return String(localized: "\(exercisesText) · \(setsText)", bundle: .module)
    }

    /// « 5 exercices · 16 séries » for strength, « Sortie facile · 45 min » for a run.
    static func detail(of routine: RoutineDay) -> String? {
        switch routine.kind {
        case .strength:
            guard !routine.exercises.isEmpty else { return nil }
            let sets = routine.exercises.reduce(0) { $0 + $1.sets }
            return strengthDetail(exercises: routine.exercises.count, sets: sets)
        case .run:
            var parts = [routine.runType?.localizedName ?? String(localized: "Course", bundle: .module)]
            if let minutes = routine.runTargetMinutes {
                parts.append(String(localized: "\(minutes) min", bundle: .module))
            } else if let km = routine.runTargetKm {
                parts.append(PulseUnits.current.distance(kilometres: km, maxFractionDigits: 1, grouped: true))
            }
            return parts.joined(separator: " · ")
        }
    }
}

extension WidgetSnapshot {
    /// The snapshot with the streak, the week, the next session and the load.
    public func adding(_ planning: WidgetPlanning?) -> WidgetSnapshot {
        guard let planning else { return self }
        var snapshot = self
        snapshot.streak = planning.streak
        snapshot.week = planning.week
        snapshot.nextSession = planning.nextSession
        snapshot.loadRatio = planning.loadRatio
        return snapshot
    }
}

extension PlanningService {
    /// The dated week, the streak and the load of the last 28 days, for the widgets.
    public func widgetPlanning() async throws -> WidgetPlanning {
        let overview = try await overview()
        let now = now()
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -28, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        // The load only reads the duration and RPE of sessions: their headers (#214).
        let sessions = try await workouts.sessionHeaders(from: start, to: end)
        let extra = await activities?.loadSessions(from: start, to: end, excluding: sessions) ?? []
        let ratio = TrainingLoad.acwr(sessions: sessions, extra: extra, historyStart: overview.loadHistoryStart, now: now,
                                      calendar: calendar)?.ratio
        return WidgetPlanning.make(overview: overview, loadRatio: ratio, now: now, calendar: calendar)
    }
}
