import Foundation
import PulseDomain

/// La tendance projetée du 1RM estimé d'un exercice (issue #150, d'après Overload §7.10) : un modèle linéaire-log
/// `1RM(t) = a + b × ln(t)`, ajusté par moindres carrés sur le meilleur 1RM estimé (Brzycki) de chaque semaine, `t` en semaines
/// depuis le début de l'entraînement, plus 1. Le gain projeté est plafonné à 4 % du 1RM actuel par mois. Calcul pur.
public enum StrengthTrend {
    /// Au moins 6 semaines avec des données…
    public static let minimumWeeks = 6
    /// … réparties sur au moins 8 semaines.
    public static let minimumSpanWeeks = 8
    /// La courbe projetée s'arrête à 12 semaines.
    public static let horizonWeeks = 12
    /// Le gain projeté plafonne à 4 % du 1RM actuel par mois (environ +50 % par an, le haut d'une première année).
    public static let maximumMonthlyGain = 0.04
    /// Au-delà d'un an, l'objectif à long terme n'a pas de date.
    public static let goalHorizonWeeks = 52
    static let weekSeconds: TimeInterval = 7 * 86_400
    static let monthSeconds: TimeInterval = 30.44 * 86_400

    /// Le meilleur 1RM estimé d'une semaine, daté du début de la semaine.
    public struct Point: Sendable, Equatable {
        public var weekStart: Date
        public var oneRepMaxKg: Double

        public init(weekStart: Date, oneRepMaxKg: Double) {
            self.weekStart = weekStart
            self.oneRepMaxKg = oneRepMaxKg
        }
    }

    /// La série qui atteint un objectif à long terme : sa séance, elle-même et sa date.
    public struct GoalHit: Sendable, Equatable {
        public var sessionID: UUID
        public var setID: UUID
        public var date: Date
    }

    /// Le modèle ajusté : `intercept + slope × ln(t)`, `t` en semaines depuis `origin`, plus 1.
    public struct Fit: Sendable, Equatable {
        /// `a` : le 1RM estimé du modèle à `t = 1`.
        public var intercept: Double
        /// `b` : le gain par unité de `ln(t)`.
        public var slope: Double
        public var origin: Date

        /// Faux quand `slope ≤ 0` : la fiche dit « Stable sur la période » et ne trace rien.
        public var isRising: Bool { slope > 0 }

        /// Le modèle sans plafond à `date`.
        public func value(at date: Date) -> Double {
            intercept + slope * log(StrengthTrend.modelWeeks(date, origin: origin))
        }

        /// Le 1RM estimé projeté à `date`, gain plafonné à 4 % du 1RM actuel par mois.
        public func projected(at date: Date, now: Date) -> Double {
            let current = value(at: now)
            let months = max(0, date.timeIntervalSince(now) / StrengthTrend.monthSeconds)
            return min(value(at: date), current * (1 + StrengthTrend.maximumMonthlyGain * months))
        }

        /// La courbe en pointillés, une valeur par semaine de `now` à +12 semaines ; vide sans tendance positive.
        public func projection(now: Date) -> [Point] {
            guard isRising else { return [] }
            return (0...StrengthTrend.horizonWeeks).map { weeks in
                let date = now.addingTimeInterval(Double(weeks) * StrengthTrend.weekSeconds)
                return Point(weekStart: date, oneRepMaxKg: projected(at: date, now: now))
            }
        }

        /// Le rythme actuel, en kilos de 1RM estimé par mois : la pente du modèle aujourd'hui (`slope / t`), plafonnée ; 0 sans
        /// tendance positive.
        public func monthlyRateKg(now: Date) -> Double {
            guard isRising else { return 0 }
            let perWeek = slope / StrengthTrend.modelWeeks(now, origin: origin)
            let perMonth = perWeek * StrengthTrend.monthSeconds / StrengthTrend.weekSeconds
            return min(perMonth, value(at: now) * StrengthTrend.maximumMonthlyGain)
        }

        /// Le jour où le modèle, plafonné, atteint `targetOneRepMaxKg` : aujourd'hui s'il est déjà à portée, `nil` au-delà d'un
        /// an ou sans tendance positive.
        public func goalDate(targetOneRepMaxKg target: Double, now: Date) -> Date? {
            guard isRising else { return nil }
            let current = value(at: now)
            guard current > 0 else { return nil }
            if target <= current { return now }
            let solvedWeeks = exp((target - intercept) / slope) - 1
            let solved = origin.addingTimeInterval(solvedWeeks * StrengthTrend.weekSeconds)
            let capped = now.addingTimeInterval((target / current - 1) / StrengthTrend.maximumMonthlyGain * StrengthTrend.monthSeconds)
            let date = max(solved, capped)
            guard date.timeIntervalSince(now) <= Double(StrengthTrend.goalHorizonWeeks) * StrengthTrend.weekSeconds else { return nil }
            return date
        }
    }

    /// Le meilleur 1RM estimé de chaque semaine, du lundi au dimanche quel que soit le premier jour de semaine de `calendar`
    /// (le dimanche aux États-Unis), comme la série et le planning, de la plus ancienne à la plus récente, sur les séries de
    /// travail (normales ou à l'échec) de 12 répétitions au plus des séances terminées ou abandonnées. Échauffements et
    /// dégressives n'y entrent pas.
    public static func weeklyPoints(sessions: [WorkoutSession], exercise: ExerciseReference, calendar: Calendar) -> [Point] {
        var best: [Date: Double] = [:]
        var calendar = calendar
        calendar.firstWeekday = 2
        for session in sessions where session.status == .completed || session.status == .abandoned {
            for set in session.sets where set.exercise == exercise && (set.setType == .working || set.setType == .failure) {
                guard let reps = set.actualReps, let estimate = OneRepMax.brzycki(weightKg: set.actualWeightKg ?? 0, reps: reps),
                      let week = calendar.dateInterval(of: .weekOfYear, for: session.startedAt)?.start else { continue }
                best[week] = max(best[week] ?? 0, estimate)
            }
        }
        return best.map { Point(weekStart: $0.key, oneRepMaxKg: $0.value) }.sorted { $0.weekStart < $1.weekStart }
    }

    /// La première séance terminée ou abandonnée avec l'exercice, échauffement compris.
    public static func firstSession(sessions: [WorkoutSession], exercise: ExerciseReference) -> Date? {
        sessions.filter { ($0.status == .completed || $0.status == .abandoned) && $0.sets.contains { $0.exercise == exercise } }
            .map(\.startedAt).min()
    }

    /// Le début de l'entraînement : la date de saisie de l'ancienneté moins sa durée forfaitaire, au plus tard la première
    /// séance de l'exercice ; sans ancienneté, la première séance.
    public static func origin(trainingAge: TrainingAge?, declaredAt: Date?, firstSession: Date, calendar: Calendar) -> Date {
        guard let trainingAge, let declaredAt,
              let start = calendar.date(byAdding: .month, value: -trainingAge.months, to: declaredAt) else { return firstSession }
        return min(start, firstSession)
    }

    /// Le modèle ajusté par moindres carrés sur `ln(t)`, ou `nil` sans 6 semaines de données réparties sur 8 semaines.
    public static func fit(_ points: [Point], origin: Date) -> Fit? {
        guard points.count >= minimumWeeks, let first = points.first?.weekStart, let last = points.last?.weekStart,
              Int((last.timeIntervalSince(first) / weekSeconds).rounded()) + 1 >= minimumSpanWeeks else { return nil }
        let xs = points.map { log(modelWeeks($0.weekStart, origin: origin)) }
        let ys = points.map(\.oneRepMaxKg)
        let count = Double(points.count)
        let meanX = xs.reduce(0, +) / count
        let meanY = ys.reduce(0, +) / count
        let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        let sxx = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard sxx > 0 else { return nil }
        let slope = sxy / sxx
        return Fit(intercept: meanY - slope * meanX, slope: slope, origin: origin)
    }

    /// La première série de travail (normale ou à l'échec, comme la tendance), faite après la fixation de l'objectif, à sa
    /// charge ou plus et à ses répétitions ou plus. Échauffements et séries dégressives ne comptent pas.
    public static func goalReachingSet(_ goal: LongTermGoal, sessions: [WorkoutSession], exercise: ExerciseReference) -> GoalHit? {
        let done = sessions.filter { $0.status == .completed || $0.status == .abandoned }.sorted { $0.startedAt < $1.startedAt }
        for session in done {
            let sets = session.sets.filter { $0.exercise == exercise }.sorted { $0.order < $1.order }
            for set in sets where (set.completedAt ?? session.startedAt) >= goal.setAt
                && goal.isReached(setType: set.setType, weightKg: set.actualWeightKg, reps: set.actualReps) {
                return GoalHit(sessionID: session.id, setID: set.id, date: set.completedAt ?? session.startedAt)
            }
        }
        return nil
    }

    /// `t` du modèle : semaines depuis l'origine, plus 1, jamais sous 1.
    static func modelWeeks(_ date: Date, origin: Date) -> Double {
        max(1, date.timeIntervalSince(origin) / weekSeconds + 1)
    }
}
