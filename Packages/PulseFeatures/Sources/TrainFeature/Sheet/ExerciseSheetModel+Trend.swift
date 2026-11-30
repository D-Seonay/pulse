import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// La tendance projetée du 1RM estimé d'un exercice, telle que la fiche la montre (issue #150).
public enum ExerciseTrendState: Equatable, Sendable {
    /// Exercice sans charge × répétitions (poids du corps, assisté, tenu) : pas de 1RM estimé.
    case unavailable
    /// Moins de 6 semaines de données, ou réparties sur moins de 8 semaines.
    case notEnoughData
    /// Pente nulle ou négative : « Stable sur la période », sans projection.
    case stable
    /// En hausse, au rythme du jour en kilos de 1RM estimé par mois, plafonné à 4 % du 1RM actuel.
    case rising(monthlyRateKg: Double)
}

/// Où en est l'objectif à long terme d'un exercice.
public enum LongTermGoalStatus: Equatable, Sendable {
    /// Une série faite après la fixation l'a atteint, à cette date (🎯).
    case reached(Date)
    /// Le modèle l'atteint vers cette date, dans l'année.
    case expected(Date)
    /// Au-delà d'un an, ou sans tendance positive.
    case beyondAYear
    /// Pas encore assez de séances pour une tendance.
    case waitingForTrend
}

extension ExerciseSheetModel {
    /// Faux quand l'exercice ne demande pas le RPE en séance.
    public var rpeEnabled: Bool {
        exerciseSettings?.rpeEnabled ?? true
    }

    /// Faux quand l'exercice n'a pas de progression proposée.
    public var progressionEnabled: Bool {
        exerciseSettings?.progressionEnabled ?? true
    }

    public var longTermGoal: LongTermGoal? {
        exerciseSettings?.longTermGoal
    }

    /// « Rythme actuel : +1,8 kg de 1RM estimé par mois », « Stable sur la période », ou ce qu'il manque ; `nil` hors charge.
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

    /// La même chose dite à VoiceOver, en kilos écrits en toutes lettres.
    public var trendSpokenText: String? {
        guard case .rising(let rate) = trendState else { return trendText }
        let kilos = PulseSpoken.kilos((rate * 10).rounded() / 10)
        return String(localized: "Rythme actuel : plus \(kilos) de maximum estimé par mois", bundle: .module)
    }

    /// « 100 kg × 5 » ; `nil` sans objectif.
    public var goalText: String? {
        longTermGoal.map { "\(PulseUnits.current.weight($0.weightKg, maxFractionDigits: 2)) × \($0.reps)" }
    }

    /// « Atteint le 2 novembre », « Vers mars 2027 », « Plus d'un an au rythme actuel » ; `nil` sans objectif.
    public var goalStatusText: String? {
        switch goalStatus {
        case nil:
            return nil
        case .reached(let date):
            return String(localized: "Atteint le \(dateText(date))", bundle: .module)
        case .expected(let date):
            let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "fr_FR"),
                                         calendar: calendar, timeZone: calendar.timeZone)
            return String(localized: "Vers \(date.formatted(style.month(.wide).year()))", bundle: .module)
        case .beyondAYear:
            return String(localized: "Plus d'un an au rythme actuel", bundle: .module)
        case .waitingForTrend:
            return String(localized: "La date estimée viendra avec la tendance.", bundle: .module)
        }
    }

    // MARK: - Réglages

    /// Demande ou non le RPE de l'exercice en séance, et le montre ou non dans les dernières séances. Les autres réglages sont
    /// gardés.
    public func setRPEEnabled(_ enabled: Bool) async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu enregistrer ce réglage.", bundle: .module)) {
            $0.rpeEnabled = enabled
        }
        applyHistory(of: history)
    }

    /// Propose ou non une progression pour l'exercice. Les autres réglages sont gardés.
    public func setProgressionEnabled(_ enabled: Bool) async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu enregistrer ce réglage.", bundle: .module)) {
            $0.progressionEnabled = enabled
        }
    }

    /// Fixe l'objectif à long terme, daté de maintenant : une charge positive et de 1 à 12 répétitions, sinon rien ne change.
    /// Le même objectif réenregistré garde sa date : la série qui l'a déjà atteint reste marquée.
    public func setLongTermGoal(weightKg: Double, reps: Int) async {
        // Au demi-gramme près : la charge a pu faire l'aller-retour par les livres.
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

    /// Retire l'objectif à long terme.
    public func clearLongTermGoal() async {
        await saveSettings(failure: String(localized: "Pulse n'a pas pu retirer l'objectif.", bundle: .module)) {
            $0.longTermGoal = nil
        }
    }

    // MARK: - Interne

    /// Ajuste la tendance sur l'historique lu, puis situe l'objectif. L'origine du temps vient de l'ancienneté du profil.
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

    /// Situe l'objectif : atteint par une série, daté par le modèle (Brzycki), au-delà d'un an, ou en attente de tendance.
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

    /// Lit les réglages de l'exercice (ou en crée), applique `change`, enregistre ; en cas d'échec, l'écran garde l'état stocké.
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
