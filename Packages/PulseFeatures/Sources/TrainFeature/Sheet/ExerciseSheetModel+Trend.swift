import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The projected trend of an exercise's estimated 1RM, as the detail screen shows it (issue #150).
public enum ExerciseTrendState: Equatable, Sendable {
    /// Exercise without load × reps (bodyweight, assisted, held): no estimated 1RM.
    case unavailable
    /// Less than 6 weeks of data, or spread over less than 8 weeks.
    case notEnoughData
    /// Zero or negative slope: « Stable sur la période », without a projection.
    case stable
    /// Rising, at the current rate in kilos of estimated 1RM per month, capped at 4% of the current 1RM.
    case rising(monthlyRateKg: Double)
}

/// Where an exercise's long-term goal stands.
public enum LongTermGoalStatus: Equatable, Sendable {
    /// A set done after the goal was set reached it, on this date (🎯).
    case reached(Date)
    /// The model reaches it around this date, within the year.
    case expected(Date)
    /// Beyond a year, or without a positive trend.
    case beyondAYear
    /// Not enough sessions yet for a trend.
    case waitingForTrend
}

extension ExerciseSheetModel {
    /// False when the exercise does not ask for the RPE during the session.
    public var rpeEnabled: Bool {
        exerciseSettings?.rpeEnabled ?? true
    }

    /// False when the exercise has no suggested progression.
    public var progressionEnabled: Bool {
        exerciseSettings?.progressionEnabled ?? true
    }

    public var longTermGoal: LongTermGoal? {
        exerciseSettings?.longTermGoal
    }

    /// « Rythme actuel : +1,8 kg de 1RM estimé par mois », « Stable sur la période », or what is missing; `nil` without a load.
    public var trendText: String? {
        switch trendState {
        case .unavailable:
            return nil
        case .notEnoughData:
            return String(localized: "La tendance apparaîtra après 6 semaines de séances réparties sur 8 semaines.", bundle: .module)
        case .stable:
            return String(localized: "Stable sur la période", bundle: .module)
        case .rising(let rate):
            let kilos = PulseUnits.current.weight(rate, maxFractionDigits: 1)
            return String(localized: "Rythme actuel : +\(kilos) de 1RM estimé par mois", bundle: .module)
        }
    }

    /// The same thing spoken for VoiceOver, with kilos written out in full.
    public var trendSpokenText: String? {
        guard case .rising(let rate) = trendState else { return trendText }
        let kilos = PulseSpoken.kilos((rate * 10).rounded() / 10)
        return String(localized: "Rythme actuel : plus \(kilos) de maximum estimé par mois", bundle: .module)
    }

    /// « 100 kg × 5 »; `nil` without a goal.
    public var goalText: String? {
        longTermGoal.map { "\(PulseUnits.current.weight($0.weightKg, maxFractionDigits: 2)) × \($0.reps)" }
    }

    /// « Atteint le 2 novembre », « Vers mars 2027 », « Plus d'un an au rythme actuel »; `nil` without a goal.
    public var goalStatusText: String? {
        switch goalStatus {
        case nil:
            return nil
        case .reached(let date):
            return String(localized: "Atteint le \(dateText(date))", bundle: .module)
        case .expected(let date):
            let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current,
                                         calendar: calendar, timeZone: calendar.timeZone)
            return String(localized: "Vers \(date.formatted(style.month(.wide).year()))", bundle: .module)
        case .beyondAYear:
            return String(localized: "Plus d'un an au rythme actuel", bundle: .module)
        case .waitingForTrend:
            return String(localized: "La date estimée viendra avec la tendance.", bundle: .module)
        }
    }

    // MARK: - Settings

    /// Asks for the exercise's RPE during the session or not, and shows it or not in the last sessions. The other settings are
    /// kept.
    public func setRPEEnabled(_ enabled: Bool) async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu enregistrer ce réglage.", bundle: .module)) {
            $0.rpeEnabled = enabled
        }
        applyHistory(of: history)
    }

    /// Suggests a progression for the exercise or not. The other settings are kept.
    public func setProgressionEnabled(_ enabled: Bool) async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu enregistrer ce réglage.", bundle: .module)) {
            $0.progressionEnabled = enabled
        }
    }

    /// Sets the long-term goal, dated now: a positive load and 1 to 12 reps, otherwise nothing changes.
    /// The same goal saved again keeps its date: the set that already reached it stays marked.
    public func setLongTermGoal(weightKg: Double, reps: Int) async {
        // To the half gram: the load may have made the round trip through pounds.
        let kept = longTermGoal.flatMap { abs($0.weightKg - weightKg) < 0.0005 && $0.reps == reps ? $0.setAt : nil }
        let goal = LongTermGoal(weightKg: weightKg, reps: reps, setAt: kept ?? environment.now())
        guard goal.isValid else {
            errorMessage = String(localized: "Un objectif se fixe avec une charge et 1 à 12 répétitions.", bundle: .module)
            return
        }
        await saveSettings(failure: String(localized: "Pulse n'a pas pu enregistrer l'objectif.", bundle: .module)) {
            $0.longTermGoal = goal
        }
    }

    /// Removes the long-term goal.
    public func clearLongTermGoal() async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu retirer l'objectif.", bundle: .module)) {
            $0.longTermGoal = nil
        }
    }

    // MARK: - Internal

    /// Adjusts the trend to the history read, then locates the goal. The time origin comes from the profile's age.
    func applyTrend(profile: UserProfile?) {
        let now = environment.now()
        guard let info, info.loadKind == .external, !info.tracksDuration else {
            trendFit = nil
            trendState = .unavailable
            projection = []
            asksTrainingAge = false
            applyGoal()
            return
        }
        let fit = StrengthTrend.firstSession(sessions: history, exercise: reference).flatMap { first in
            let origin = StrengthTrend.origin(trainingAge: profile?.trainingAge, declaredAt: profile?.trainingAgeSetAt,
                                              firstSession: first, calendar: calendar)
            return StrengthTrend.fit(StrengthTrend.weeklyPoints(sessions: history, exercise: reference, calendar: calendar),
                                     origin: origin)
        }
        trendFit = fit
        trendState = fit.map { $0.isRising ? .rising(monthlyRateKg: $0.monthlyRateKg(now: now)) : .stable } ?? .notEnoughData
        projection = fit?.projection(now: now).map { ChartPoint(date: $0.weekStart, value: $0.oneRepMaxKg) } ?? []
        asksTrainingAge = fit != nil && profile?.trainingAge == nil
        applyGoal()
    }

    /// Locates the goal: reached by a set, dated by the model (Brzycki), beyond a year, or waiting for a trend.
    func applyGoal() {
        guard let goal = longTermGoal else {
            goalStatus = nil
            return
        }
        if let hit = StrengthTrend.goalReachingSet(goal, sessions: history, exercise: reference) {
            goalStatus = .reached(hit.date)
        } else if let fit = trendFit {
            let target = OneRepMax.brzycki(weightKg: goal.weightKg, reps: goal.reps) ?? goal.weightKg
            goalStatus = fit.goalDate(targetOneRepMaxKg: target, now: environment.now()).map { .expected($0) } ?? .beyondAYear
        } else {
            goalStatus = .waitingForTrend
        }
    }

    /// Reads the exercise's settings (or creates them), applies `change`, saves; on failure, the screen keeps the stored state.
    private func saveSettings(failure: String, _ change: (inout ExerciseSettings) -> Void) async {
        let now = environment.now()
        do {
            var current = try await environment.exerciseSettings.settings(for: reference)
                ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
            change(&current)
            current.updatedAt = now
            try await environment.exerciseSettings.save(current)
            exerciseSettings = current
            errorMessage = nil
            applyGoal()
        } catch {
            errorMessage = failure
        }
    }
}
