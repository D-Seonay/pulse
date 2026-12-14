import Foundation
import PulseDomain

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
