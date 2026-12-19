import Foundation
import PulseDomain
import PulseServices

extension OnboardingModel {
    /// Les modèles de la bibliothèque, le recommandé en tête, les autres dans l'ordre de la bibliothèque.
    public var templates: [ProgramTemplate] {
        let all = environment.library.programTemplates
        guard let recommended = all.first(where: { $0.id == recommendedTemplateID }) else { return all }
        return [recommended] + all.filter { $0.id != recommended.id }
    }

    /// Les unités du parcours : le poids dans l'unité du brouillon, la taille et les distances d'après la région. Pendant
    /// l'onboarding, l'unité de l'app (`PulseUnits.current`) n'est pas encore celle du brouillon : elle le devient au profil
    /// terminé, quand la racine le relit.
    public var units: PulseUnits {
        PulseUnits(weightUnit: profile.weightUnit, measurementSystem: environment.measurementSystem)
    }

    /// La date proposée quand la date de naissance est renseignée à la main : trente ans avant aujourd'hui.
    public var suggestedBirthDate: Date {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: environment.now())
        return calendar.date(byAdding: .year, value: -30, to: today) ?? today
    }

    /// Les jours de la semaine sans repos obligatoire : au plus autant de séances par semaine.
    public var freeWeekdayCount: Int {
        Weekday.allCases.count - Set(profile.restWeekdays).count
    }

    /// Vrai quand les séances par semaine dépassent les jours laissés libres par les repos obligatoires : l'écran le signale.
    public var sessionsExceedFreeDays: Bool {
        profile.trainingDaysPerWeek > freeWeekdayCount
    }

    /// Vrai quand la taille est vide ou dans les bornes des Paramètres (`HeightLimits`, 100 à 250 cm) : « 1780 » ne passe pas.
    public var isHeightValid: Bool {
        profile.heightCm.map { HeightLimits.centimeters.contains($0) } ?? true
    }

    /// Vrai quand le poids, en kilos quelle que soit l'unité du champ, est vide ou dans les bornes d'une pesée
    /// (`BodyService.weightRange`, 20 à 400 kg).
    public var isWeightValid: Bool {
        profile.weightKg.map { BodyService.weightRange.contains($0) } ?? true
    }

    /// « Continuer » reste inactif à l'étape du profil tant que la taille ou le poids sort de ses bornes.
    public var canContinueFromProfile: Bool {
        isHeightValid && isWeightValid
    }

    /// Le message sous le champ de la taille ; `nil` quand elle est vide ou valide.
    public var heightError: String? {
        isHeightValid ? nil : OnboardingCopy.invalidHeightMessage
    }

    /// Le message sous le champ du poids, avec les bornes dans l'unité du champ ; `nil` quand il est vide ou valide.
    public var weightError: String? {
        isWeightValid ? nil : OnboardingCopy.invalidWeightMessage(units: units)
    }

    /// La dernière date de naissance possible : aujourd'hui.
    public var latestBirthDate: Date {
        environment.now()
    }

    /// Le retour est offert dès le profil, sauf pendant la lecture des nuits (la calibration qui commence ne s'interrompt pas).
    public var canGoBack: Bool {
        guard step.rawValue >= OnboardingStep.profile.rawValue else { return false }
        guard step == .calibration else { return true }
        switch calibration {
        case .idle, .reading: return false
        case .scored, .needsCheckIn: return true
        }
    }

    /// Le niveau en course ne se demande que si le curseur met des sorties dans la semaine.
    public var asksRunningLevel: Bool {
        requestedRuns > 0
    }
}
