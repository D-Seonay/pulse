import Foundation
import PulseDomain
import PulseRecoveryEngine

/// What to start: a routine with the day's adjustments, or a free session.
public struct SessionLaunch: Sendable, Equatable {
    public var title: String
    /// The day to do, adjusted or not; `nil` for a free session.
    public var day: RoutineDay?
    /// The day as planned before the category adjustments: it is used to say what the day changed.
    public var plannedDay: RoutineDay?
    public var programID: UUID?
    public var applied: [SessionAdjustment]
    public var refused: [SessionAdjustment]
    public var policy: ProgressionPolicy
    /// The start and end of a past session entered after the fact (spec M4 §19.4); `nil` for a live session.
    public var past: DateInterval?
    /// The factor applied to the suggested loads: 0.9 during a deload week (spec M6 §10), 1 otherwise.
    public var loadFactor: Double
    /// During a deload, the start of the deload: loads start from the sessions before it, so that the 10% drop does not
    /// compound from one session to the next.
    public var historyLimit: Date?

    public init(title: String, day: RoutineDay?, plannedDay: RoutineDay? = nil, programID: UUID? = nil,
                applied: [SessionAdjustment] = [], refused: [SessionAdjustment] = [], policy: ProgressionPolicy,
                past: DateInterval? = nil, loadFactor: Double = 1) {
        self.title = title
        self.day = day
        self.plannedDay = plannedDay
        self.programID = programID
        self.applied = applied
        self.refused = refused
        self.policy = policy
        self.past = past
        self.loadFactor = loadFactor
    }

    /// With a score and adaptation enabled, the day is adjusted by the category. « Séance d'origine » (or overreaching, which has
    /// no other session) starts the planned day and refuses the category adjustments. During a deload week accepted or planned
    /// by the block (#247), the day loses 40% of its sets before anything else, its loads drop by 10% and do not go up; if
    /// refused, the deload is noted among the refused adjustments (spec M6 §10). Without a deload, the intensification week of
    /// a block (`block`) raises the target RPE before the category adjustments (`BlockSchedule`). `checkIn` is the day's
    /// check-in: its answer on pain sets the increase, measured or estimated score (`ProgressionPolicy.make`, #273).
    public static func routine(_ day: RoutineDay, programID: UUID?, recovery: DailyRecovery?, originalChosen: Bool,
                               profile: UserProfile?, checkIn: CheckIn? = nil, deload: DeloadStatus = .none,
                               block: BlockToday? = nil) -> SessionLaunch {
        // A mixed day carries no deload nor intensification, applied or refused: its flow ignores them.
        let deload = day.isMixed ? DeloadStatus.none : deload
        let block = day.isMixed ? nil : block
        let intensified = !deload.isActive && block?.isIntensification == true ? BlockAdjuster.intensify(day) : nil
        let base = deload.isActive ? DeloadAdjuster.apply(day).day : intensified?.day ?? day
        var launch = adapted(day, programID: programID, recovery: recovery, originalChosen: originalChosen, profile: profile,
                             checkIn: checkIn, base: base)
        switch deload {
        case .active(let since, _), .planned(let since, _):
            let isPlanned = if case .planned = deload { true } else { false }
            launch.applied.insert(isPlanned ? DeloadAdjuster.plannedAdjustment : DeloadAdjuster.adjustment, at: 0)
            launch.policy.allowsIncrease = false
            launch.loadFactor = DeloadAdjuster.loadFactor
            launch.historyLimit = since
        case .declined:
            launch.refused.insert(DeloadAdjuster.adjustment, at: 0)
        case .none:
            break
        }
        if let intensified { launch.applied.insert(contentsOf: intensified.adjustments, at: 0) }
        return launch
    }

    // swiftlint:disable function_parameter_count
    /// The launch of `base` (the planned day, or already lightened by the deload) with the category adjustments.
    private static func adapted(_ day: RoutineDay, programID: UUID?, recovery: DailyRecovery?, originalChosen: Bool,
                                profile: UserProfile?, checkIn: CheckIn?, base: RoutineDay) -> SessionLaunch {
        let adaptationEnabled = profile?.adaptationEnabled ?? true
        let overreached = recovery?.category == .overreached
        let policy = ProgressionPolicy.make(recovery: recovery, adaptationEnabled: adaptationEnabled,
                                            startsOriginalAfterOverreach: overreached, checkInPain: checkIn?.answers.pain)
        guard adaptationEnabled, let recovery else {
            return SessionLaunch(title: day.name, day: base, plannedDay: day, programID: programID, policy: policy)
        }
        let adjusted = SessionAdjuster.adjust(base, category: recovery.category)
        if originalChosen || overreached {
            return SessionLaunch(title: day.name, day: base, plannedDay: day, programID: programID,
                                 refused: adjusted.adjustments, policy: policy)
        }
        return SessionLaunch(title: day.name, day: adjusted.day, plannedDay: day, programID: programID,
                             applied: adjusted.adjustments, policy: policy)
    }
    // swiftlint:enable function_parameter_count

    public static func free(policy: ProgressionPolicy) -> SessionLaunch {
        SessionLaunch(title: String(localized: "Séance libre", bundle: .module), day: nil, policy: policy)
    }

    /// A past session to enter over `interval`: the routine as planned, or an empty session. That day's score does not
    /// adjust it, and the load increase stays allowed (« il faut toujours progresser ») **(builder's choice)**.
    public static func past(_ day: RoutineDay?, programID: UUID?, interval: DateInterval) -> SessionLaunch {
        SessionLaunch(title: day?.name ?? String(localized: "Séance libre", bundle: .module), day: day, plannedDay: day,
                      programID: day == nil ? nil : programID, policy: ProgressionPolicy(allowsIncrease: true), past: interval)
    }
}
