import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A plateau on an exercise: the best estimated 1RM (Brzycki) has not been beaten for at least four counted sessions and
/// three weeks. This is not a verdict: the text states the calculation, and the leads remain suggestions.
public struct ExercisePlateau: Sendable, Equatable {
    public var exercise: ExerciseReference
    /// The best estimated 1RM before the latest counted sessions: the last progression.
    public var bestKg: Double
    /// The date of the session of that best 1RM.
    public var bestDate: Date
    /// The best estimated 1RM of the counted sessions since: at most `bestKg`.
    public var recentBestKg: Double
    /// The sessions counted since the best 1RM, all without progress: at least `PlateauDetector.sessionCount`.
    public var sessionCount: Int
    /// The date of the last counted session.
    public var lastDate: Date
    /// The sessions done in the meantime while tired, in deload or in a comeback after a break, left out of the calculation.
    public var excludedCount: Int

    public init(exercise: ExerciseReference, bestKg: Double, bestDate: Date, recentBestKg: Double, sessionCount: Int,
                lastDate: Date, excludedCount: Int) {
        self.exercise = exercise
        self.bestKg = bestKg
        self.bestDate = bestDate
        self.recentBestKg = recentBestKg
        self.sessionCount = sessionCount
        self.lastDate = lastDate
        self.excludedCount = excludedCount
    }
}

/// The plateau calculation. Pure: the sessions are read before the call.
///
/// For each completed or abandoned session (like the detail screen's curve and records), the exercise's best set gives
/// an estimated 1RM (Brzycki, external load, 1 to 12 reps). Sessions done at moderate fatigue, in overreaching or during
/// a deload do not count: a session does not keep its recovery category, but it keeps the day's adjustments, applied or
/// refused, which give it away (see `counts(_:)`). A comeback session, more than four weeks after the previous one with
/// the exercise (`LoadDropRule.layoffDays`), does not count either: its loads are lowered on purpose, and the calculation
/// restarts from it, without the sessions before the break. A session done after two to four weeks off with lower planned
/// loads (a comeback under the old scale) does not count either. The same goes for a session that kept the drop
/// proposed on a plateau (`LoadDropRule`, issue #149): without that, the lighter session would never beat the old best,
/// and the plateau would be proposed again. There is a plateau when the last four counted sessions
/// do not exceed the best 1RM of the counted sessions of the 90 days before, the most recent one does not beat the other
/// three (a rise in progress is not a plateau), and at least 21 days separate the first time that best 1RM was reached
/// from the last counted session.
public enum PlateauDetector {
    /// The number of counted sessions without progress.
    public static let sessionCount = 4
    /// The number of days, at least, between the last progression and the last counted session.
    public static let minimumDays = 21
    /// The last progression is searched in the 90 days before the counted sessions: a best 1RM from before a long break
    /// does not make a plateau during the comeback.
    public static let lookbackDays = 90
    /// With no counted session in 28 days, the exercise is no longer worked: nothing to report.
    public static let staleDays = 28
    /// A gap smaller than this is not a progression (rounding in the calculation).
    static let tolerance = 0.01

    /// One session of an exercise: its date, its best estimated 1RM and whether it counts.
    private struct Point {
        var date: Date
        var estimate: Double
        var counts: Bool
    }

    /// The plateau of `exercise` in `sessions`, or `nil`: no plateau, not enough sessions, an exercise without external
    /// load, or not worked since `staleDays`.
    public static func plateau(for exercise: ExerciseReference, in sessions: [WorkoutSession], loadKind: LoadKind, now: Date,
                               calendar: Calendar) -> ExercisePlateau? {
        guard loadKind == .external else { return nil }
        let visits = sessions
            .filter { ($0.status == .completed || $0.status == .abandoned) && contains(exercise, $0) }
            .sorted { $0.startedAt < $1.startedAt }
        let restart = lastRestart(of: exercise, in: visits, calendar: calendar)
        return detect(exercise, in: visits[(restart ?? 0)...], restarted: restart != nil, now: now, calendar: calendar)
    }

    /// The plateau of `visits`, the exercise's sessions sorted since the last comeback: that one (`restarted`) does not count.
    private static func detect(_ exercise: ExerciseReference, in visits: ArraySlice<WorkoutSession>, restarted: Bool, now: Date,
                               calendar: Calendar) -> ExercisePlateau? {
        let restartID = restarted ? visits.first?.id : nil
        let points = visits.compactMap { session in
            bestEstimate(of: exercise, in: session).map {
                Point(date: session.startedAt, estimate: $0, counts: counts(session) && session.id != restartID)
            }
        }
        let counted = points.filter(\.counts)
        guard counted.count > sessionCount, let last = counted.last, let windowStart = counted.suffix(sessionCount).first?.date,
              let staleLimit = calendar.date(byAdding: .day, value: -staleDays, to: now), last.date >= staleLimit,
              let lookbackStart = calendar.date(byAdding: .day, value: -lookbackDays, to: windowStart) else { return nil }
        // The best 1RM from before the counted sessions; on a tie, the first time it was reached: redoing the same level is not
        // a progression and does not reset the 21 days.
        let candidates = counted.dropLast(sessionCount).filter { $0.date >= lookbackStart }
        guard let best = candidates.max(by: { ($0.estimate, $1.date) < ($1.estimate, $0.date) }),
              !isRising(Array(counted.suffix(sessionCount))) else { return nil }
        let since = counted.filter { $0.date > best.date }
        guard let recentBest = since.map(\.estimate).max(), recentBest <= best.estimate + tolerance,
              LoadDropRule.calendarDays(from: best.date, to: last.date, calendar: calendar) >= minimumDays else { return nil }
        let excluded = points.filter { !$0.counts && $0.date > best.date && $0.date <= last.date }.count
        return ExercisePlateau(exercise: exercise, bestKg: best.estimate, bestDate: best.date, recentBestKg: recentBest,
                               sessionCount: since.count, lastDate: last.date, excludedCount: excluded)
    }

    /// A break of at least 14 days was a comeback before issue #149 (scale of #116): the sessions saved then may have
    /// received a drop, which can be recognized by their planned loads.
    static let legacyLayoffDays = 14

    /// The index of the last comeback in `visits` (all the sessions with the exercise, sorted, even without an estimated 1RM:
    /// five weeks at 15 reps is not a break), `nil` with no comeback. A comeback is a session whose loads were lowered on
    /// purpose: it does not count, and the sessions before it no longer serve as a reference (a best 1RM from before does not
    /// make a plateau during the climb back). It is:
    /// - a session that follows the exercise's previous session by at least `LoadDropRule.layoffDays` days;
    /// - a session that follows the previous one by at least `legacyLayoffDays` days and whose planned loads are below those
    ///   of the time before: a comeback under the old scale, which lowered loads from two weeks on;
    /// - a non-deload session that kept a plateau's drop: a plateau was seen at its start, and its planned loads are below
    ///   those done the time before. A drop reverted in one tap (« Remettre ») is not a comeback.
    /// « La fois d'avant » is the last non-deload session, the one the proposed loads start from
    /// (`WorkoutRepository.lastSets`): after a deload week, the plateau drop starts from the session before the deload.
    private static func lastRestart(of exercise: ExerciseReference, in visits: [WorkoutSession], calendar: Calendar) -> Int? {
        var restart: Int?
        var reference: WorkoutSession?
        for index in visits.indices {
            let session = visits[index]
            defer { if !session.isDeloaded { reference = session } }
            guard index > 0 else { continue }
            let pause = LoadDropRule.calendarDays(from: visits[index - 1].startedAt, to: session.startedAt, calendar: calendar)
            let lowered = reference.map { isLowered(session, after: $0, exercise: exercise) } ?? false
            if pause >= LoadDropRule.layoffDays || (pause >= legacyLayoffDays && lowered) {
                restart = index
            } else if !session.isDeloaded, lowered,
                      detect(exercise, in: visits[(restart ?? 0)..<index], restarted: restart != nil, now: session.startedAt,
                             calendar: calendar) != nil {
                restart = index
            }
        }
        return restart
    }

    /// True when the heaviest planned load of the exercise in `session` is below the heaviest done in `previous`, the last
    /// non-deload session before.
    private static func isLowered(_ session: WorkoutSession, after previous: WorkoutSession, exercise: ExerciseReference) -> Bool {
        let working = { (session: WorkoutSession) in session.sets.filter { $0.exercise == exercise && $0.setType != .warmup } }
        guard let planned = working(session).compactMap(\.plannedWeightKg).max(),
              let done = working(previous).compactMap(\.actualWeightKg).max() else { return false }
        return planned < done - 0.01
    }

    /// True when the session has at least one non-warm-up set of the exercise.
    private static func contains(_ exercise: ExerciseReference, _ session: WorkoutSession) -> Bool {
        session.sets.contains { $0.exercise == exercise && $0.setType != .warmup }
    }

    /// True when the most recent session beats all the others in the list: a rise in progress, for example after an illness,
    /// even under the old best 1RM. A session that only beats the previous one (80 × 4 then 80 × 5, alternating) does not
    /// make a rise: that is the very pattern of a plateau.
    private static func isRising(_ window: [Point]) -> Bool {
        guard let last = window.last, let earlier = window.dropLast().map(\.estimate).max() else { return false }
        return last.estimate > earlier + tolerance
    }

    /// True for a session that counts in the calculation. A session does not keep its recovery category; it keeps the day's
    /// adjustments, which are read in its place:
    /// - an applied deload leaves it out (refused, the session was done at the usual loads: it counts);
    /// - moderate fatigue always leaves a rest extended by 45 s, often a reduced volume and a capped RPE; overreaching, a
    ///   session replaced by mobility. These marks leave it out whether applied or refused: a tired day stays a tired day,
    ///   even when the original session is chosen.
    /// A session with no adjustment (no score, adaptation off, imported) counts: nothing says it was done tired.
    public static func counts(_ session: WorkoutSession) -> Bool {
        if session.isDeloaded { return false }
        return !(session.appliedAdjustments + session.refusedAdjustments).contains(where: isFatigueMark)
    }

    private static func isFatigueMark(_ adjustment: SessionAdjustment) -> Bool {
        switch adjustment.kind {
        case .volume, .rpeCap, .replaceWithMobility, .suggestRest, .swapIntervalsForEasy, .lighterIntervals, .shorterRun:
            true
        case .rest:
            (adjustment.value ?? 0) >= Double(SessionAdjuster.fatigueExtraRestSeconds)
        case .load, .deload, .blockIntensification:
            false
        }
    }

    /// The best estimated 1RM of the work sets actually done of `exercise` in `session`.
    private static func bestEstimate(of exercise: ExerciseReference, in session: WorkoutSession) -> Double? {
        session.sets
            .filter { $0.exercise == exercise && $0.setType != .warmup }
            .compactMap { set in set.actualReps.flatMap { OneRepMax.brzycki(weightKg: set.actualWeightKg ?? 0, reps: $0) } }
            .max()
    }
}

// MARK: - Upcoming session

extension PlateauDetector {
    /// The days of history read before a session to look for plateaus: the 90 days where the last progression is searched,
    /// the sessions counted since, and enough to find the last comeback.
    public static let planningHistoryDays = 240

    /// The exercises of `references` on a plateau at the start of a session (`now`): those whose loads drop by 10%
    /// (`LoadDropRule`). `sessions`: the earlier sessions, over `planningHistoryDays` days at least.
    public static func plateaus(of references: [ExerciseReference], in sessions: [WorkoutSession], directory: ExerciseDirectory,
                                now: Date, calendar: Calendar) -> Set<ExerciseReference> {
        let earlier = sessions.filter { $0.startedAt < now }
        return Set(references.filter { reference in
            plateau(for: reference, in: earlier, loadKind: directory.loadKind(of: reference), now: now, calendar: calendar) != nil
        })
    }
}

// MARK: - Texts

extension ExercisePlateau {
    private static var appLocale: Locale { PulseLocale.current }

    /// The calculation stated plainly, in the spirit of the Why screen: « Pulse estime ton 1RM avec la formule de Brzycki et garde
    /// la meilleure série de chaque séance. Ton meilleur 1RM estimé des 3 derniers mois : 100 kg le 2 novembre. Les 4 séances
    /// suivantes, sur 3 semaines, n'ont pas fait mieux (au mieux 97,5 kg). » followed, if there are any, by the excluded sessions.
    /// `spoken` writes « kilos » for VoiceOver.
    public func explanation(calendar: Calendar, spoken: Bool = false) -> String {
        let best = kilos(bestKg, spoken: spoken)
        let recent = kilos(recentBestKg, spoken: spoken)
        let date = Self.dateText(bestDate, calendar: calendar)
        let weeks = max(1, calendar.dateComponents([.day], from: calendar.startOfDay(for: bestDate),
                                                    to: calendar.startOfDay(for: lastDate)).day ?? 0) / 7
        let duration = weeks <= 1 ? String(localized: "1 semaine", bundle: .module)
            : String(localized: "\(weeks) semaines", bundle: .module)
        var text = String(localized: """
            Pulse estime ton 1RM avec la formule de Brzycki et garde la meilleure série de chaque séance. Ton meilleur 1RM estimé \
            des 3 derniers mois : \(best) le \(date). Les \(sessionCount) séances suivantes, sur \(duration), n'ont pas fait \
            mieux (au mieux \(recent)).
            """, bundle: .module)
        if excludedCount == 1 {
            text += " " + String(localized: "1 séance faite en fatigue, en décharge ou en reprise n'est pas comptée.", bundle: .module)
        } else if excludedCount > 1 {
            text += " " + String(localized: "\(excludedCount) séances faites en fatigue, en décharge ou en reprise ne sont pas comptées.",
                                 bundle: .module)
        }
        return text
    }

    /// The three leads, to try one at a time. `variant`: the name of a variant proposed by `ReplacementPlanner` (a content
    /// alternative or an exercise of the same movement pattern), if there is one.
    public static func tips(variant: String?) -> [String] {
        let variantTip = variant.map {
            String(localized: "Le remplacer quelques semaines par une variante, comme \($0).", bundle: .module)
        } ?? String(localized: "Le remplacer quelques semaines par une variante proche.", bundle: .module)
        return [
            String(localized: "Changer de schéma de séries, par exemple de 5 × 5 à 4 × 8.", bundle: .module),
            String(localized: "Décharger cet exercice seul une semaine : charges −10 % et moins de séries, puis repartir.",
                   bundle: .module),
            variantTip
        ]
    }

    private func kilos(_ value: Double, spoken: Bool) -> String {
        guard !spoken else { return LiveSessionText.kilosSpoken((value * 10).rounded() / 10) }
        let units = PulseUnits.current
        return "\(LiveSessionText.decimal((units.displayedWeight(kilograms: value) * 10).rounded() / 10)) \(units.weightSymbol)"
    }

    /// « 2 novembre ».
    private static func dateText(_ date: Date, calendar: Calendar) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: appLocale, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.day().month(.wide))
    }
}
