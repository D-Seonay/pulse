import Foundation
import PulseContent
import PulseDomain

/// The goal of a run day: none, a duration or a distance, never both (like `RunTarget`).
public enum RunGoal: Sendable, Equatable {
    case none
    case minutes(Int)
    case kilometres(Double)
}

/// The shape of a run goal, without its value: what the editor has the user pick first.
public enum RunGoalKind: Sendable, Equatable, CaseIterable {
    case none
    case duration
    case distance
}

extension RunGoal {
    public var kind: RunGoalKind {
        switch self {
        case .none: .none
        case .minutes: .duration
        case .kilometres: .distance
        }
    }
}

/// The bounds the editor imposes on a run day's goal, and its starting values.
public enum RunDayRules {
    public static let minutes = 10...240
    public static let minutesStep = 5
    public static let kilometres = 1.0...60.0
    public static let kilometresStep = 1.0
    /// The type of a run added in one gesture.
    public static let defaultType = RunType.easy
    /// The duration and the distance offered when switching from one goal to the other.
    public static let defaultMinutes = 30
    public static let defaultKilometres = 5.0

    /// 30 min for an easy run or intervals, 1 h for a long run.
    public static func defaultGoal(for type: RunType) -> RunGoal {
        switch type {
        case .easy, .intervals: .minutes(defaultMinutes)
        case .long: .minutes(60)
        }
    }

    /// The goal clamped to its bounds.
    public static func clamped(_ goal: RunGoal) -> RunGoal {
        switch goal {
        case .none: .none
        case .minutes(let value): .minutes(min(max(value, minutes.lowerBound), minutes.upperBound))
        case .kilometres(let value): .kilometres(min(max(value, kilometres.lowerBound), kilometres.upperBound))
        }
    }
}

/// Creates and edits a run day without saving it: each function returns a copy of the day.
public enum RunDayEditor {
    /// A run day ready to go: named after its type, with the given goal or the one for its type.
    public static func make(type: RunType = RunDayRules.defaultType, goal: RunGoal? = nil, order: Int) -> RoutineDay {
        let day = RoutineDay(order: order, name: type.localizedName, kind: .run, runType: type)
        return setGoal(goal ?? RunDayRules.defaultGoal(for: type), in: day)
    }

    /// The saved goal; if a day carries a duration and a distance, the duration wins, as in the display.
    public static func goal(of day: RoutineDay) -> RunGoal {
        if let minutes = day.runTargetMinutes { return .minutes(minutes) }
        if let kilometres = day.runTargetKm { return .kilometres(kilometres) }
        return .none
    }

    /// Changes the type. The day takes the new type's name: a run has no other name on screen. The goal stays, except for
    /// intervals, which become guided (`IntervalWorkout.standard`, no goal); leaving intervals removes their blocks and
    /// restores the new type's goal if none was left.
    public static func setType(_ type: RunType, in day: RoutineDay) -> RoutineDay {
        guard day.runType != type else { return day }
        var result = day
        result.runType = type
        result.name = type.localizedName
        if type == .intervals {
            return setIntervals(day.runIntervals ?? .standard, in: result)
        }
        if result.runIntervals != nil { return setIntervals(nil, in: result) }
        return result
    }

    /// Guides the run by the blocks of an intervals workout, clamped to their bounds: they replace the goal. `nil` removes the
    /// blocks and restores the type's goal, so the run stays guided by something.
    public static func setIntervals(_ intervals: IntervalWorkout?, in day: RoutineDay) -> RoutineDay {
        guard let intervals else {
            var result = day
            result.runIntervals = nil
            guard goal(of: result) == .none else { return result }
            return setGoal(RunDayRules.defaultGoal(for: result.runType ?? RunDayRules.defaultType), in: result)
        }
        var result = setGoal(.none, in: day)
        result.runIntervals = intervals.clamped
        return result
    }

    /// Sets the goal, clamped to the bounds of `RunDayRules`: a duration clears the distance, and the other way round.
    public static func setGoal(_ goal: RunGoal, in day: RoutineDay) -> RoutineDay {
        var result = day
        result.runTargetMinutes = nil
        result.runTargetKm = nil
        switch RunDayRules.clamped(goal) {
        case .none: break
        case .minutes(let minutes): result.runTargetMinutes = minutes
        case .kilometres(let kilometres): result.runTargetKm = kilometres
        }
        return result
    }

    /// The run day put back in shape: one type, a single goal within its bounds, no exercise; blocks within their bounds
    /// for guided intervals, which then have no goal, and no blocks for any other type.
    static func normalized(_ day: RoutineDay) -> RoutineDay {
        var result = setGoal(goal(of: day), in: day)
        result.runType = day.runType ?? RunDayRules.defaultType
        result.exercises = []
        if result.runType == .intervals, let intervals = day.runIntervals {
            result = setIntervals(intervals, in: result)
        } else {
            result.runIntervals = nil
        }
        return result
    }
}
