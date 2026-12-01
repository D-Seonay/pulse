import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension RunLaunch {
    /// La course planifiée du jour, après l'ajustement du moteur, titrée comme la carte de l'accueil.
    /// `.swapIntervalsForEasy` → `runType: .easy`, `adjustmentNote` « au lieu du fractionné » ; un fractionné guidé, sans
    /// objectif, part pour sa durée estimée (`IntervalWorkout.estimatedMinutes`) ;
    /// `.lighterIntervals` → le fractionné allégé de l'ajustement, `adjustmentNote` « 6 répétitions au lieu de 8 » ;
    /// `.suggestRest` → objectif gardé, `adjustmentNote` « repos conseillé aujourd'hui ».
    /// Un fractionné guidé part avec ses blocs et sans objectif de durée ni de distance : ses blocs en tiennent lieu.
    public static func planned(_ day: RoutineDay, programID: UUID?, adjusted: AdjustedSession?) -> RunLaunch {
        let kinds = adjusted?.adjustments.map(\.kind) ?? []
        var runType = day.runType
        var intervals = runType == .intervals ? day.runIntervals : nil
        var note: String?
        var minutes = day.runTargetMinutes
        var kilometres = day.runTargetKm
        // Même priorité que la carte de l'accueil : le repos conseillé passe avant l'échange du fractionné.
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
        }
        return RunLaunch(
            title: runType?.localizedName ?? day.name, programID: programID, routineDayID: day.id, runType: runType,
            targetMinutes: intervals == nil ? minutes : nil, targetKm: intervals == nil ? kilometres : nil,
            adjustmentNote: note, intervals: intervals)
    }

    /// Une course lancée depuis l'onglet Séance, sans objectif.
    public static func free() -> RunLaunch {
        RunLaunch(title: String(localized: "Course libre", bundle: .module))
    }
}
