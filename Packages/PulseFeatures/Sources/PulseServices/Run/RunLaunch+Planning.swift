import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension RunLaunch {
    /// Today's planned run, after the engine's adjustment, titled like the Today card.
    /// `.swapIntervalsForEasy` → `runType: .easy`, `adjustmentNote` « au lieu du fractionné »; a guided intervals workout, with no
    /// target, starts for its estimated duration (`IntervalWorkout.estimatedMinutes`);
    /// `.lighterIntervals` → the adjustment's lighter intervals workout, `adjustmentNote` « 6 répétitions au lieu de 8 »;
    /// `.shorterRun` → the adjustment's shortened targets, `adjustmentNote` « raccourcie de 20 %, fatigue modérée »;
    /// `.suggestRest` → target kept, `adjustmentNote` « repos conseillé aujourd'hui ».
    /// A guided intervals workout starts with its blocks and with no duration or distance target: its blocks stand in for them.
    /// `paceSource`: the best recent effort (`RunPaceReferences`), where the run's target pace comes from as it starts
    /// (easy outing replacing an intervals workout included); `easesPace`: moderate fatigue, the easy range shifts by 10 s/km.
    public static func planned(_ day: RoutineDay, programID: UUID?, adjusted: AdjustedSession?, paceSource: RunPaceEffort? = nil,
                               easesPace: Bool = false) -> RunLaunch {
        let kinds = adjusted?.adjustments.map(\.kind) ?? []
        var runType = day.runType
        var intervals = runType == .intervals ? day.runIntervals : nil
        var note: String?
        var minutes = day.runTargetMinutes
        var kilometres = day.runTargetKm
        // Same priority as the Today card: the suggested rest comes before the intervals swap.
        if kinds.contains(.suggestRest) {
            note = String(localized: "repos conseillé aujourd'hui", bundle: .module)
        } else if kinds.contains(.swapIntervalsForEasy) {
            runType = .easy
            if let guided = intervals {
                minutes = guided.estimatedMinutes()
                kilometres = nil
            }
            intervals = nil
            note = String(localized: "au lieu du fractionné", bundle: .module)
        } else if kinds.contains(.lighterIntervals), let before = intervals, let lighter = adjusted?.day.runIntervals {
            intervals = lighter
            note = String(localized: "\(lighter.repetitions) répétitions au lieu de \(before.repetitions)", bundle: .module)
        } else if kinds.contains(.shorterRun), let shorter = adjusted?.day {
            minutes = shorter.runTargetMinutes
            kilometres = shorter.runTargetKm
            note = String(localized: "raccourcie de 20 %, fatigue modérée", bundle: .module)
        }
        return RunLaunch(
            title: runType?.localizedName ?? day.name, programID: programID, routineDayID: day.id, runType: runType,
            targetMinutes: intervals == nil ? minutes : nil, targetKm: intervals == nil ? kilometres : nil,
            adjustmentNote: note, intervals: intervals,
            paceTarget: RunPaceTarget.make(runType: runType, intervals: intervals, source: paceSource, eased: easesPace))
    }

    /// A run started from the Session tab, with no target.
    public static func free() -> RunLaunch {
        RunLaunch(title: String(localized: "Course libre", bundle: .module))
    }
}
