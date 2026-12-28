import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The card of a strength session: title, badge, summary of the day's work and buttons.
struct StrengthCard: Equatable {
    enum Badge: Equatable {
        case adjusted, planned
        /// An accepted deload week lightens the session (spec M6 §10).
        case deload
    }

    var title: String
    var badge: Badge
    var summary: SessionSummary
    /// « Pourquoi ? » only makes sense if an adjustment exists, kept or left.
    var showsWhy: Bool
    /// « Rétablir la séance d'origine » or « Revenir à l'ajustée », as on the « Pourquoi » screen; nil without an adjustment.
    var originButton: String?
    var startButton: String
    /// The week of the block and its instruction (#247), « Semaine 5 / 6 · Intensification : RPE visé + 0,5 »; nil without a block.
    var blockNote: String?
}

/// The card of a run: type, target and, under a low score, the instruction of the day. « Démarrer la course » starts `launch`,
/// the run as the card shows it (intervals swapped for an easy outing under moderate fatigue).
struct RunCard: Equatable {
    var title: String
    var target: String?
    /// The target as VoiceOver speaks it, when it differs from the display (the blocks of guided intervals).
    var targetSpoken: String?
    var suggestion: String?
    /// « Allure cible 6:10–6:40 /km », or « Allure des efforts 4:45–4:55 /km » for guided intervals; `nil` without a target.
    var pace: String?
    /// The target as VoiceOver speaks it: « Allure cible : 6 minutes 10 à 6 minutes 40 par kilomètre ».
    var paceSpoken: String?
    var launch: RunLaunch
    /// A run is already finished today: no instruction and no « Démarrer la course ».
    var isDone = false
}

/// What the « Séance du jour » card shows, based on today's session and the score.
enum SessionCardState: Equatable {
    /// Before the first read of the program: the card says it is reading, never « Aucune séance prévue » by mistake.
    case loading
    case strength(StrengthCard)
    /// Overreaching on a strength day: 20 min of mobility or full rest, user's choice; the planned session stays available.
    case mobilityOrRest(dayName: String)
    case run(RunCard)
    /// `suggestsMobility`: today's score is under 65, the card offers 20 min of mobility.
    case rest(next: NextSession?, suggestsMobility: Bool)
    case noProgram
    /// Today's strength session is finished: its recap replaces « Démarrer ».
    case done(DoneCard)
    /// A session is in progress: the card offers to resume it.
    case inProgress(title: String)

    static let mobilityThreshold = 65.0

    /// A session in progress takes priority over everything else. The recap of the finished session only replaces the strength card: a
    /// rest, run or mobility day keeps its own. A run done today (`runDone`) removes the start from the run card.
    /// `programID` is the active program, which the started run points back to. `paceSource`: the best recent effort, where the
    /// target pace of a run comes from.
    static func make(session: TodaySession, score: TodayScore?, directory: ExerciseDirectory, done: DoneCard? = nil,
                     runDone: Bool = false, inProgressTitle: String? = nil, programID: UUID? = nil,
                     paceSource: RunPaceEffort? = nil) -> SessionCardState {
        if let inProgressTitle {
            return .inProgress(title: inProgressTitle)
        }
        let state = planned(session: session, score: score, directory: directory, programID: programID, paceSource: paceSource)
        if case .strength = state, let done {
            return .done(done)
        }
        if case .run(var card) = state, runDone {
            card.isDone = true
            card.suggestion = nil
            return .run(card)
        }
        return state
    }

    /// Without a score for the day (before 4:00, check-in to do), the session stays planned: no adjustment is offered,
    /// and « Séance d'origine » would be refused for lack of a score to change.
    private static func planned(session: TodaySession, score: TodayScore?, directory: ExerciseDirectory,
                                programID: UUID?, paceSource: RunPaceEffort?) -> SessionCardState {
        let today: DailyRecovery? = if case .scored(let recovery)? = score { recovery } else { nil }
        let status = today == nil ? .planned : session.status
        switch session.plannedDay {
        case .noProgram:
            return .noProgram
        case .rest(let next):
            // The raw score, not the rounded one: 64.6 shows as « 65 » but is still moderate fatigue.
            let suggestsMobility = today.map { $0.score < mobilityThreshold } ?? false
            return .rest(next: next, suggestsMobility: suggestsMobility)
        case .run(let day):
            let suggestion = status == .adjusted ? session.adjusted.flatMap(runSuggestion) : nil
            // The adjustment goes with the run only while it holds: once « Séance d'origine » is restored, the run stays as planned.
            // Without a score, the target pace is that of an ordinary day; under moderate fatigue, it slips by 10 s/km.
            let launch = RunLaunch.planned(day, programID: programID, adjusted: status == .adjusted ? session.adjusted : nil,
                                           paceSource: paceSource, easesPace: today != nil && session.easesRunPace)
            // Guided intervals show their blocks as they will start, lightened under moderate fatigue; swapped for an easy
            // outing, the estimated duration it will start with.
            return .run(RunCard(title: day.runType?.localizedName ?? day.name,
                                target: launch.intervals.map(PulseIntervalText.summary)
                                    ?? runTarget(minutes: launch.targetMinutes, kilometres: launch.targetKm),
                                targetSpoken: launch.intervals.map(PulseIntervalText.summarySpoken), suggestion: suggestion,
                                pace: launch.paceTarget.map { paceText($0) },
                                paceSpoken: launch.paceTarget.map { paceText($0, spoken: true) },
                                launch: launch))
        case .strength(let day):
            var state = strength(day, session: session, status: status, directory: directory)
            if case .strength(var card) = state, let block = session.block {
                // A mixed day is neither lightened nor intensified by the block: the note is the week alone.
                card.blockNote = day.isMixed ? BlockText.weekLine(block.week) : BlockText.sessionNote(block, isDeload: session.isDeload)
                // A deload or a block instruction is explained in « Pourquoi ? », as soon as there is a score for the day.
                card.showsWhy = card.showsWhy || (today != nil && !WhyChanges.blockChanges(session).isEmpty)
                state = .strength(card)
            }
            return state
        }
    }

    private static func strength(_ day: RoutineDay, session: TodaySession, status: TodaySession.Status,
                                 directory: ExerciseDirectory) -> SessionCardState {
        switch status {
        case .adjusted:
            guard let adjusted = session.adjusted, !adjusted.isReplacedByMobility else {
                return .mobilityOrRest(dayName: day.name)
            }
            return .strength(StrengthCard(
                title: session.title ?? day.name, badge: .adjusted, summary: SessionSummary.make(day: adjusted.day, directory: directory),
                showsWhy: true, originButton: String(localized: "Rétablir la séance d'origine", bundle: .module),
                startButton: String(localized: "Démarrer la séance", bundle: .module)))
        case .restored:
            let base = session.baseDay ?? day
            return .strength(StrengthCard(
                title: session.isDeload ? session.title ?? day.name : day.name, badge: session.isDeload ? .deload : .planned,
                summary: SessionSummary.make(day: base, directory: directory),
                showsWhy: true, originButton: String(localized: "Revenir à l'ajustée", bundle: .module),
                startButton: String(localized: "Démarrer quand même", bundle: .module)))
        case .planned:
            let base = session.baseDay ?? day
            return .strength(StrengthCard(
                title: session.isDeload ? session.title ?? day.name : day.name, badge: session.isDeload ? .deload : .planned,
                summary: SessionSummary.make(day: base, directory: directory),
                showsWhy: false, originButton: nil, startButton: String(localized: "Démarrer la séance", bundle: .module)))
        }
    }

    private static func runSuggestion(_ adjusted: AdjustedSession) -> String? {
        let kinds = adjusted.adjustments.map(\.kind)
        if kinds.contains(.suggestRest) {
            return String(localized: "Surmenage : repos conseillé aujourd'hui, la course peut attendre.", bundle: .module)
        }
        if let swap = adjusted.adjustments.first(where: { $0.kind == .swapIntervalsForEasy }) {
            // Guided intervals have no planned duration: the adjustment applies to their estimated duration.
            if let minutes = swap.value.map({ Int($0) }) {
                return String(localized: "Fatigue modérée : remplace le fractionné par une sortie facile de \(minutes) min.",
                              bundle: .module)
            }
            return String(localized: "Fatigue modérée : remplace le fractionné par une sortie facile de même durée.", bundle: .module)
        }
        if adjusted.adjustments.contains(where: { $0.kind == .shorterRun }) {
            return String(localized: "Fatigue modérée : sortie longue raccourcie de 20 %, à allure facile.", bundle: .module)
        }
        if let lighter = adjusted.adjustments.first(where: { $0.kind == .lighterIntervals }),
           let after = adjusted.day.runIntervals?.repetitions {
            let before = after + Int(abs(lighter.value ?? 0))
            return String(localized: "Fatigue modérée : \(after) répétitions au lieu de \(before), même effort et même récupération.",
                          bundle: .module)
        }
        return nil
    }

    /// « Allure cible 6:10–6:40 /km », « Allure des efforts 4:45–4:55 /km » ; `spoken`: « Allure cible : 6 minutes 10 à
    /// 6 minutes 40 par kilomètre ». Per mile in a region that uses miles.
    static func paceText(_ target: RunPaceTarget, spoken: Bool = false) -> String {
        let range = target.range
        if spoken {
            let text = PulseSpoken.paceRange(fastest: range.fastest, slowest: range.slowest)
            return target.kind == .effort ? String(localized: "Allure des efforts : \(text)", bundle: .module)
                : String(localized: "Allure cible : \(text)", bundle: .module)
        }
        let text = PulseUnits.current.paceRange(fastest: range.fastest, slowest: range.slowest)
        return target.kind == .effort ? String(localized: "Allure des efforts \(text)", bundle: .module)
            : String(localized: "Allure cible \(text)", bundle: .module)
    }

    /// « 40 min », « 8 km » or « 40 min · 8 km »; `nil` without a target.
    static func runTarget(_ day: RoutineDay) -> String? {
        runTarget(minutes: day.runTargetMinutes, kilometres: day.runTargetKm)
    }

    /// « 40 min », « 8 km » or « 40 min · 8 km »; `nil` without a target.
    static func runTarget(minutes: Int?, kilometres: Double?) -> String? {
        var parts: [String] = []
        if let minutes {
            parts.append(PulseFormat.duration(minutes: minutes))
        }
        if let km = kilometres {
            parts.append(PulseUnits.current.distance(kilometres: km, maxFractionDigits: 1, grouped: true))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
