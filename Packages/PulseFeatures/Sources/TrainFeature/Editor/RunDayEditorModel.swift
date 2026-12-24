import Foundation
import Observation
import PulseDomain
import PulseServices

/// What prevents a run from being saved.
public enum RunDayEditorError: Error, Equatable, Sendable {
    /// The program or the run no longer exists.
    case missing
}

/// The editor of a run day: its type and its goal, a duration, a distance or nothing. As for a routine, changes are
/// made on a draft: nothing is saved before `save()`.
@MainActor
@Observable
public final class RunDayEditorModel {
    public private(set) var day: RoutineDay
    /// True once the run has been read, whether it was found or not.
    public private(set) var hasLoaded = false
    /// True if the program or the day cannot be found, or if the day is not a run.
    public private(set) var isMissing = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let environment: TrainEnvironment
    @ObservationIgnored private let programID: UUID
    private var saved: RoutineDay
    /// The last duration and the last distance set: switching from one goal to the other and back does not lose the value.
    @ObservationIgnored private var lastMinutes = RunDayRules.defaultMinutes
    @ObservationIgnored private var lastKilometres = RunDayRules.defaultKilometres
    /// The shape of the last goal set; `nil` as long as none was set (a run read already guided). Leaving guided intervals
    /// gives it back, instead of the default goal of the type.
    @ObservationIgnored private var lastGoalKind: RunGoalKind?
    /// The last intervals described and the last effort lengths: turning guidance off, or switching from duration to distance,
    /// and back loses nothing.
    @ObservationIgnored private var lastIntervals: IntervalWorkout?
    @ObservationIgnored private var lastEffortSeconds = 60
    @ObservationIgnored private var lastEffortMeters = 400

    public init(environment: TrainEnvironment, programID: UUID, dayID: UUID) {
        self.environment = environment
        self.programID = programID
        let placeholder = RoutineDay(id: dayID, order: 0, name: "", kind: .run)
        day = placeholder
        saved = placeholder
    }

    /// Reads the run. No effect once read: the draft is not undone. If the read fails, the screen shows an error.
    public func load() async {
        guard !hasLoaded else { return }
        do {
            let program = try await environment.programs.program(id: programID)
            if let found = program?.days.first(where: { $0.id == day.id }), found.kind == .run {
                day = found
                saved = found
                remember(goal)
            } else {
                isMissing = true
            }
            hasLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette course.", bundle: .module)
        }
    }

    // MARK: - Reading

    /// The type of the run; a run saved without a type reads as an easy outing.
    public var type: RunType {
        day.runType ?? RunDayRules.defaultType
    }

    public var goal: RunGoal {
        RunDayEditor.goal(of: day)
    }

    public var goalKind: RunGoalKind {
        goal.kind
    }

    /// True if the draft differs from what is saved.
    public var hasChanges: Bool {
        day != saved
    }

    /// The guided intervals; `nil` for a free run, guided by its goal.
    public var intervals: IntervalWorkout? {
        day.runIntervals
    }

    /// The shape of the effort of the intervals: a duration or a distance.
    public var effortKind: RunGoalKind {
        switch day.runIntervals?.effort {
        case .seconds?: .duration
        case .meters?, nil: .distance
        }
    }

    // MARK: - Draft

    /// Changes the type: the run takes the name of the new type. Switching to intervals takes back the last intervals described;
    /// leaving them gives back the last goal set.
    public func setType(_ type: RunType) {
        let wasGuided = intervals != nil
        if wasGuided { lastIntervals = intervals }
        day = RunDayEditor.setType(type, in: day)
        if let lastIntervals, intervals != nil, !wasGuided {
            day = RunDayEditor.setIntervals(lastIntervals, in: day)
        }
        if wasGuided, intervals == nil { restoreGoal() }
    }

    /// Switches to a goal of duration, of distance, or to none, taking back the last value set for that shape.
    public func setGoalKind(_ kind: RunGoalKind) {
        guard kind != goalKind else { return }
        switch kind {
        case .none:
            day = RunDayEditor.setGoal(.none, in: day)
            lastGoalKind = RunGoalKind.none
        case .duration: day = RunDayEditor.setGoal(.minutes(lastMinutes), in: day)
        case .distance: day = RunDayEditor.setGoal(.kilometres(lastKilometres), in: day)
        }
        remember(goal)
    }

    public func setMinutes(_ minutes: Int) {
        day = RunDayEditor.setGoal(.minutes(minutes), in: day)
        remember(goal)
    }

    public func setKilometres(_ kilometres: Double) {
        day = RunDayEditor.setGoal(.kilometres(kilometres), in: day)
        remember(goal)
    }

    /// Guides the intervals by their blocks (the last one described, otherwise the one offered by default), or goes back to a goal.
    public func setGuided(_ guided: Bool) {
        guard guided != (intervals != nil) else { return }
        if !guided { lastIntervals = intervals }
        day = RunDayEditor.setIntervals(guided ? lastIntervals ?? .standard : nil, in: day)
        if !guided { restoreGoal() }
    }

    /// Gives back the last goal set, with its last value; with no goal set, the day keeps the one of its type.
    private func restoreGoal() {
        switch lastGoalKind {
        case .duration?: day = RunDayEditor.setGoal(.minutes(lastMinutes), in: day)
        case .distance?: day = RunDayEditor.setGoal(.kilometres(lastKilometres), in: day)
        case .none?, nil: break
        }
    }

    /// Modifies the guided intervals; no effect for a free run. Values are brought back within their bounds.
    public func updateIntervals(_ change: (inout IntervalWorkout) -> Void) {
        guard var workout = intervals else { return }
        change(&workout)
        day = RunDayEditor.setIntervals(workout, in: day)
        switch workout.clamped.effort {
        case .seconds(let seconds): lastEffortSeconds = seconds
        case .meters(let meters): lastEffortMeters = meters
        }
    }

    /// Switches the effort to a duration or a distance, taking back the last value set for that shape. Without a goal,
    /// nothing changes: an effort always has a length.
    public func setEffortKind(_ kind: RunGoalKind) {
        guard kind != effortKind else { return }
        switch kind {
        case .none: return
        case .duration: updateIntervals { $0.effort = .seconds(lastEffortSeconds) }
        case .distance: updateIntervals { $0.effort = .meters(lastEffortMeters) }
        }
    }

    // MARK: - Saving

    /// Saves the run in its program, in its place.
    public func save() async throws {
        guard !isMissing else { throw RunDayEditorError.missing }
        guard let program = try await environment.programs.program(id: programID),
              program.days.contains(where: { $0.id == day.id }) else { throw RunDayEditorError.missing }
        let updated = ProgramEditor.replaceDay(day, in: program, now: environment.now())
        try await environment.programs.save(updated)
        if let stored = updated.days.first(where: { $0.id == day.id }) {
            day = stored
            saved = stored
        }
    }

    private func remember(_ goal: RunGoal) {
        switch goal {
        case .none: return
        case .minutes(let minutes): lastMinutes = minutes
        case .kilometres(let kilometres): lastKilometres = kilometres
        }
        lastGoalKind = goal.kind
    }
}
