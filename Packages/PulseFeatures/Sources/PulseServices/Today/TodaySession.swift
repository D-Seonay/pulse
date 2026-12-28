import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Today's session: the program's, adjusted to the score, or restored if the user kept the original.
public struct TodaySession: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case planned, adjusted, restored
    }

    public var plannedDay: PlannedDay
    public var adjusted: AdjustedSession?
    public var originalChosen: Bool
    /// True during a deload week, accepted or planned by the block: the strength day loses 40% of its sets (spec M6 §10, #247).
    public var isDeload: Bool
    /// What current pains changed in the planned day (#245): `plannedDay` is already without the removed exercises.
    public var painChanges: [PainChange]
    /// The active program's block week (#247); `nil` with no block in progress.
    public var block: BlockToday?
    /// The category of today's score; `nil` with no score.
    public var category: RecoveryCategory?

    /// `recovery` is today's score: none before 4:00 or while no score exists. Instructions apply in the order of
    /// `BlockSchedule`: pains (`painChanges`, already removed or replaced in `plannedDay`), then the deload, or failing that the
    /// block's intensification, then the score, which adjusts the day obtained.
    public init(plannedDay: PlannedDay, recovery: DailyRecovery?, deload: Bool = false, painChanges: [PainChange] = [],
                block: BlockToday? = nil) {
        self.plannedDay = plannedDay
        self.painChanges = painChanges
        self.block = block
        // A mixed day is never lightened by a deload: it runs on its own stopwatch (`DeloadAdjuster`).
        isDeload = deload && plannedDay.routineDay?.kind == .strength && plannedDay.routineDay?.isMixed != true
        let base = plannedDay.routineDay.map { Self.base(of: $0, deload: deload, block: block) }
        adjusted = recovery.flatMap { recovery in
            base.map { SessionAdjuster.adjust($0, category: recovery.category) }
        }
        originalChosen = recovery?.originalSessionChosen == true
        category = recovery?.category
    }

    /// True when the target pace of an easy or long run slows by 10 s/km: moderate fatigue, unless the original session was
    /// restored (it then goes as planned).
    public var easesRunPace: Bool {
        category == .moderateFatigue && status != .restored
    }

    /// The same session under another score: the planned day, the deload (`deload`, otherwise the session's), the pains and the
    /// block stay.
    public func rescored(_ recovery: DailyRecovery?, deload: Bool? = nil) -> TodaySession {
        TodaySession(plannedDay: plannedDay, recovery: recovery, deload: deload ?? isDeload, painChanges: painChanges, block: block)
    }

    /// The planned day after the deload, or failing that the block's intensification; before the score.
    private static func base(of day: RoutineDay, deload: Bool, block: BlockToday?) -> RoutineDay {
        if deload { return DeloadAdjuster.apply(day).day }
        if block?.isIntensification == true { return BlockAdjuster.intensify(day).day }
        return day
    }

    /// True during the block's planned deload week; false for an early deload (ACWR).
    public var isPlannedDeload: Bool {
        isDeload && block?.isPlannedDeload == true
    }

    /// The intensification week's instruction when it changes the session: not during a deload, nor on a run day, nor when no RPE
    /// can go up.
    public var intensification: SessionAdjustment? {
        guard !isDeload, block?.isIntensification == true, let day = originalDay else { return nil }
        return BlockAdjuster.intensify(day).adjustments.first
    }

    /// Planned as long as no adjustment applies (no score, rest, or optimal score); restored only if there was one.
    public var status: Status {
        guard let adjusted, !adjusted.adjustments.isEmpty else { return .planned }
        return originalChosen ? .restored : .adjusted
    }

    public var originalDay: RoutineDay? { plannedDay.routineDay }

    /// The planned day, lightened during a deload or intensified by the block: what « Séance d'origine » starts.
    public var baseDay: RoutineDay? {
        originalDay.map { Self.base(of: $0, deload: isDeload, block: block) }
    }

    /// The day to do: the adjusted one while the adjustment holds, the planned day (lightened during a deload) otherwise.
    public var activeDay: RoutineDay? {
        status == .adjusted ? adjusted?.day : baseDay
    }

    /// True if the session is lightened: in a deload, or adjusted with at least one adjustment other than the advised rest.
    public var isLightened: Bool {
        if isDeload { return true }
        guard status == .adjusted, let adjusted else { return false }
        return adjusted.adjustments.contains { $0.kind != .rest }
    }

    public var title: String? {
        guard let day = originalDay else { return nil }
        switch day.kind {
        case .run:
            return day.runType?.localizedName ?? day.name
        case .strength:
            if isDeload { return String(localized: "\(day.name), décharge", bundle: .module) }
            guard status == .adjusted, adjusted?.isVolumeReduced == true else { return day.name }
            return String(localized: "\(day.name), volume allégé", bundle: .module)
        }
    }
}
