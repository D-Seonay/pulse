import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// One line per engine adjustment, with what it changes in practice; or the reason why there is none. On optimal
/// and normal days, the day's load increases follow; on a fatigue day, loads stay those of last time,
/// except a decrease of the day, which is always said.
enum WhyChanges {
    typealias Change = WhyContent.Change

    /// `listsLoads` false: the session is done, the day's loads are no longer relevant. `painHold`: the check-in pain answer
    /// when it alone closes the increase (`painHold(checkIn:recovery:)`).
    static func make(recovery: DailyRecovery, session: TodaySession, directory: ExerciseDirectory,
                     loadAdjustments: [SessionAdjustment]?, listsLoads: Bool = true, painHold: Int? = nil) -> [Change] {
        guard let original = session.originalDay else {
            return [Change(pill: "✓", title: String(localized: "Pas de séance aujourd'hui : rien à ajuster.", bundle: .module),
                           detail: nil)]
        }
        // In the order the instructions apply (`BlockSchedule`): pains, deload or block, then the day's score.
        let pains = painChanges(session.painChanges, directory: directory) + blockChanges(session)
        guard let adjusted = session.adjusted, !adjusted.adjustments.isEmpty else {
            let nothing = Change(pill: "✓", title: String(localized: "Rien à alléger aujourd'hui.", bundle: .module), detail: nil)
            // A pain, a deload or the block already changed the session: « rien à alléger » would contradict it.
            return (pains.isEmpty ? [nothing] : pains) + (listsLoads ? loadChanges(recovery.category, plannedDay: session.plannedDay,
                                                                                   adjustments: loadAdjustments,
                                                                                   painHold: painHold) : [])
        }
        let changes = adjusted.adjustments.map { change(for: $0, adjusted: adjusted, original: original, directory: directory) }
        return pains + changes + (listsLoads ? loadChanges(recovery.category, plannedDay: session.plannedDay,
                                                           adjustments: loadAdjustments, painHold: painHold) : [])
    }

    /// The day's deload and the block week's instruction (#247): planned or anticipated deload (ACWR), planned
    /// deload week made normal by a recent anticipated deload, or intensification. Nothing during accumulation, which
    /// adds nothing to the usual progression.
    static func blockChanges(_ session: TodaySession) -> [Change] {
        // A mixed day runs on its own stopwatch: no block instruction applies to it.
        guard session.originalDay?.kind == .strength, session.originalDay?.isMixed != true else { return [] }
        if session.isPlannedDeload, let week = session.block?.week {
            let detail = String(localized: """
                Semaine \(week.number) / \(week.total), la dernière du bloc : la décharge était prévue, Pulse ne te la propose pas.
                """, bundle: .module)
            return [Change(pill: "\u{2193}", title: DeloadAdjuster.plannedAdjustment.reason, detail: detail)]
        }
        if session.isDeload {
            let detail = String(localized: """
                Ta charge des 7 derniers jours a dépassé 1,5 fois ta moyenne des 4 semaines : une semaine plus légère avant de reprendre.
                """, bundle: .module)
            return [Change(pill: "\u{2193}", title: String(localized: "Décharge anticipée : volume −40 %, charges −10 %", bundle: .module),
                           detail: detail)]
        }
        if let block = session.block, block.week.phase == .deload, block.plannedDeloadSkipped {
            let detail = String(localized: "Tu as fait une décharge anticipée il y a moins de 10 jours : pas de seconde décharge.",
                                bundle: .module)
            return [Change(pill: "=", title: String(localized: "Semaine de décharge prévue rendue normale", bundle: .module),
                           detail: detail)]
        }
        if let intensification = session.intensification, let week = session.block?.week {
            let increase = PulseFormat.decimal(intensification.value ?? BlockAdjuster.intensificationRPEIncrease, maxFractionDigits: 1)
            let detail = String(localized: """
                Semaine \(week.number) / \(week.total) du bloc, juste avant la décharge : mêmes séries, RPE plafonné à 9.
                """, bundle: .module)
            return [Change(pill: "+" + increase, title: intensification.reason, detail: detail)]
        }
        return []
    }

    /// One line per exercise an ongoing pain replaced or removed (#245): « Écarté aux haltères remplacé par
    /// Écarté à la machine : épaule douloureuse ». The first says the program itself does not change.
    static func painChanges(_ changes: [PainChange], directory: ExerciseDirectory) -> [Change] {
        changes.enumerated().map { index, change in
            let pill = if case .removed = change.kind { "\u{2212}1" } else { "→" }
            let healed = PainFollowUpAnswer.healed.label(for: change.area)
            let detail = index == 0
                ? String(localized: "Ton programme ne change pas : l'exercice revient quand tu réponds « \(healed) ».", bundle: .module)
                : nil
            return Change(pill: pill, title: PainText.change(change, directory: directory), detail: detail)
        }
    }

    private static func change(for adjustment: SessionAdjustment, adjusted: AdjustedSession, original: RoutineDay,
                               directory: ExerciseDirectory) -> Change {
        let title = adjustment.reason
        switch adjustment.kind {
        case .volume:
            return Change(pill: "\u{2212}\(adjusted.removedSets)", title: title,
                          detail: lostSets(adjusted: adjusted, original: original, directory: directory))
        case .rpeCap:
            let cap = PulseFormat.decimal(adjustment.value ?? SessionAdjuster.fatigueRPECap, maxFractionDigits: 1)
            let detail = String(localized: "Arrête-toi deux répétitions avant l'échec sur chaque série de travail.", bundle: .module)
            return Change(pill: cap, title: title, detail: detail)
        case .rest:
            let extra = adjustment.value.map { "+" + PulseFormat.integer($0, unit: nil) } ?? "+"
            return Change(pill: extra, title: title,
                          detail: longerRest(adjusted: adjusted, original: original, directory: directory),
                          spokenDetail: longerRest(adjusted: adjusted, original: original, directory: directory, spoken: true))
        case .replaceWithMobility:
            let minutes = PulseFormat.integer(adjustment.value ?? Double(SessionAdjuster.mobilityMinutes), unit: nil)
            return Change(pill: minutes, title: title,
                          detail: String(localized: "La séance prévue reste disponible avec « Rétablir la séance d'origine ».",
                                         bundle: .module))
        case .swapIntervalsForEasy:
            // A swapped guided intervals session: the reason gives its estimated duration, the detail says how it is calculated.
            return Change(pill: "→", title: title, detail: adjustment.value == nil ? nil : estimatedDurationDetail)
        case .lighterIntervals:
            let removed = PulseFormat.integer(abs(adjustment.value ?? 1), unit: nil)
            return Change(pill: "\u{2212}\(removed)", title: title,
                          detail: String(localized: "Même échauffement, même effort, même récupération : seulement moins de répétitions.",
                                         bundle: .module))
        case .shorterRun:
            let pill = "\u{2212}" + PulseFormat.percent(PulseFormat.integer(SessionAdjuster.volumeReduction * 100, unit: nil))
            return Change(pill: pill, title: title,
                          detail: String(localized: "Même allure facile, seulement moins longtemps : la fatigue ne s'accumule pas.",
                                         bundle: .module))
        case .suggestRest:
            return Change(pill: "0", title: title, detail: nil)
        case .load:
            return loadChange(adjustment)
        case .deload, .blockIntensification:
            // The day's score does not produce them: the deload and the block have their own lines (`blockChanges`).
            return Change(pill: "•", title: title, detail: nil)
        }
    }

    // MARK: - Details

    /// How the duration of the easy run that replaces a guided intervals session is calculated.
    private static var estimatedDurationDetail: String {
        String(localized: "Durée estimée : échauffement, efforts, récupérations et retour au calme, un effort en distance à 6 min/km.",
               bundle: .module)
    }

    /// « Une série en moins sur : A, B et C. »; « Des séries en moins sur : … » if one of the exercises lost several.
    private static func lostSets(adjusted: AdjustedSession, original: RoutineDay, directory: ExerciseDirectory) -> String? {
        let lost = original.exercises.sorted { $0.order < $1.order }.compactMap { exercise -> (name: String, sets: Int)? in
            guard let after = adjusted.day.exercises.first(where: { $0.id == exercise.id }), after.sets < exercise.sets else {
                return nil
            }
            return (SessionPlanLine.name(of: exercise.exercise, directory: directory), exercise.sets - after.sets)
        }
        guard !lost.isEmpty else { return nil }
        let names = WhyContent.list(lost.map(\.name))
        if lost.contains(where: { $0.sets > 1 }) {
            return String(localized: "Des séries en moins sur : \(names).", bundle: .module)
        }
        return String(localized: "Une série en moins sur : \(names).", bundle: .module)
    }

    /// « 2 min 45 au lieu de 2 min sur A. »: the first exercise of the session.
    /// `spoken`: « 2 minutes 45 au lieu de 2 minutes sur A. » (units spelled out).
    private static func longerRest(adjusted: AdjustedSession, original: RoutineDay, directory: ExerciseDirectory,
                                   spoken: Bool = false) -> String? {
        guard let first = adjusted.day.exercises.min(by: { $0.order < $1.order }),
              let before = original.exercises.first(where: { $0.id == first.id }) else { return nil }
        let new = spoken ? PulseSpoken.duration(seconds: first.restSeconds) : PulseFormat.restDuration(seconds: first.restSeconds)
        let old = spoken ? PulseSpoken.duration(seconds: before.restSeconds) : PulseFormat.restDuration(seconds: before.restSeconds)
        let name = SessionPlanLine.name(of: first.exercise, directory: directory)
        return String(localized: "\(new) au lieu de \(old) sur \(name).", bundle: .module)
    }

    // MARK: - Loads

    /// Optimal and normal strength days say the day's increases, or why there are none; without load calculation
    /// (no history read), a normal day keeps « Charges inchangées ». So does a fatigue day. A decrease
    /// of the day (restart, plateau, repeated failures) is always said, even with a closed increase: it replaces « Charges
    /// inchangées », which would be wrong for the decreased exercise.
    /// On an optimal or normal day where check-in pain closes the increase (`painHold`), the line says so, followed by the decreases.
    private static func loadChanges(_ category: RecoveryCategory, plannedDay: PlannedDay,
                                    adjustments: [SessionAdjustment]?, painHold: Int?) -> [Change] {
        guard case .strength = plannedDay else { return [] }
        switch category {
        case .optimal, .normal:
            if let painHold {
                return [painHoldChange(painHold)] + (adjustments ?? []).filter { ($0.value ?? 0) < 0 }.map(loadChange)
            }
            guard let adjustments else { return category == .normal ? [unchangedLoads] : [] }
            return adjustments.isEmpty ? [noIncrease] : adjustments.map(loadChange)
        case .moderateFatigue:
            // Only the decreases: a fatigue day raises nothing, even if it was given an increase.
            let drops = (adjustments ?? []).filter { ($0.value ?? 0) < 0 }
            return drops.isEmpty ? [unchangedLoads] : drops.map(loadChange)
        case .overreached:
            return []
        }
    }

    /// The reason carries the exercise name; the pill, the load gap in the app's unit: « +2,5 », « −5 »
    /// (assistance), « 0 ».
    private static func loadChange(_ adjustment: SessionAdjustment) -> Change {
        let delta = adjustment.value ?? 0
        let units = PulseUnits.current
        let pill = switch delta {
        case ..<0: "\u{2212}" + units.weightNumber(-delta, maxFractionDigits: 2)
        case 0: "0"
        default: "+" + units.weightNumber(delta, maxFractionDigits: 2)
        }
        return Change(pill: pill, title: adjustment.reason, detail: nil)
    }

    /// The check-in pain answer when it alone closes the day's increase (`ProgressionPolicy.checkInPainBlocks`,
    /// #273): « Douleur aiguë » (0), or « Marquées » (1) for an estimated score. `nil` without a check-in or when it closes nothing.
    static func painHold(checkIn: CheckIn?, recovery: DailyRecovery) -> Int? {
        guard let pain = checkIn?.answers.pain, ProgressionPolicy.checkInPainBlocks(pain, recovery: recovery) else { return nil }
        return pain
    }

    private static func painHoldChange(_ pain: Int) -> Change {
        let title = pain == 0
            ? String(localized: "Charges de la dernière fois : douleur aiguë au check-in", bundle: .module)
            : String(localized: "Charges de la dernière fois : douleurs marquées au check-in", bundle: .module)
        return Change(pill: "=", title: title, detail: nil)
    }

    private static var noIncrease: Change {
        Change(pill: "=", title: String(localized: "Charges de la dernière fois : aucune série n'a atteint le haut de sa fourchette",
                                        bundle: .module), detail: nil)
    }

    private static var unchangedLoads: Change {
        Change(pill: "=", title: String(localized: "Charges inchangées", bundle: .module),
               detail: String(localized: "Celles de ta dernière séance, sans surcharge progressive aujourd'hui.", bundle: .module))
    }
}
