import Foundation
import PulseDomain
import PulseServices

/// The break being chosen or changed in the « Faire une pause » sheet.
public struct TrainingBreakDraft: Equatable, Sendable, Identifiable {
    /// The break being changed; `nil` for a new one.
    public var editing: UUID?
    public var reason: TrainingBreakReason
    public var firstDay: Date
    public var lastDay: Date

    public var id: UUID? { editing }
}

/// A quick length for a new break.
public enum TrainingBreakLength: CaseIterable, Sendable {
    /// Until Sunday.
    case thisWeek
    case oneWeek
    case twoWeeks
}

extension PlanningModel {
    /// The break running today or the next one to come: the Planning card shows it, with « Reprendre » and « Modifier ».
    public var currentBreak: TrainingBreak? {
        overview?.profile?.trainingBreaks.current(now: environment.now(), calendar: environment.calendar)
    }

    /// True when the break covers today.
    public var isPausedToday: Bool {
        currentBreak?.contains(environment.now(), calendar: environment.calendar) == true
    }

    /// Opens the sheet on a new break: holidays, from today until Sunday.
    public func newBreak() {
        let today = environment.calendar.startOfDay(for: environment.now())
        breakDraft = TrainingBreakDraft(editing: nil, reason: .vacation, firstDay: today,
                                        lastDay: lastDay(of: .thisWeek, from: today))
    }

    /// Opens the sheet on the current break.
    public func editBreak() {
        guard let pause = currentBreak else { return }
        breakDraft = TrainingBreakDraft(editing: pause.id, reason: pause.reason, firstDay: pause.firstDay, lastDay: pause.lastDay)
    }

    /// The last day of a break of `length` starting on `first`: the Sunday of its week, or 7 or 14 days in all.
    public func lastDay(of length: TrainingBreakLength, from first: Date) -> Date {
        let calendar = environment.calendar
        let start = calendar.startOfDay(for: first)
        let days: Int
        switch length {
        case .thisWeek:
            let monday = WeekSchedule.weekStart(of: start, calendar: calendar)
            return calendar.date(byAdding: .day, value: 6, to: monday) ?? start
        case .oneWeek: days = 6
        case .twoWeeks: days = 13
        }
        return calendar.date(byAdding: .day, value: days, to: start) ?? start
    }

    /// The earliest first day the sheet offers: two weeks back, to pause days already missed (an illness that started before
    /// opening the app).
    public var earliestBreakDay: Date {
        let today = environment.calendar.startOfDay(for: environment.now())
        return environment.calendar.date(byAdding: .day, value: -14, to: today) ?? today
    }

    /// The latest last day for a break starting on `first`.
    public func latestBreakDay(from first: Date) -> Date {
        let start = environment.calendar.startOfDay(for: first)
        return environment.calendar.date(byAdding: .day, value: UserProfile.maximumBreakDays - 1, to: start) ?? start
    }

    /// Saves the sheet's break, then reads the week again. A break that ends before today is refused: there is nothing to pause.
    public func saveBreak() async {
        guard let draft = breakDraft else { return }
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: environment.now())
        guard calendar.startOfDay(for: draft.lastDay) >= today else {
            errorMessage = String(localized: "Une pause doit aller au moins jusqu'à aujourd'hui.", bundle: .module)
            return
        }
        let pause = TrainingBreak(id: draft.editing ?? UUID(), reason: draft.reason, firstDay: draft.firstDay,
                                  lastDay: max(draft.lastDay, draft.firstDay), createdAt: environment.now())
        do {
            try await environment.service.setBreak(pause)
            errorMessage = nil
            breakDraft = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer ta pause.", bundle: .module)
        }
        await reloadKeepingActionError()
    }

    /// Ends the current break today, then reads the week again: today's session comes back.
    public func endBreak() async {
        guard let pause = currentBreak else { return }
        do {
            try await environment.service.endBreak(pause.id)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu arrêter ta pause.", bundle: .module)
        }
        breakDraft = nil
        await reloadKeepingActionError()
    }
}
