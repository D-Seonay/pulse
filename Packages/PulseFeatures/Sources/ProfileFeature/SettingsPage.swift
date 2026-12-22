import Foundation

/// Les pages des Paramètres, dans l'ordre du sommaire : une entrée par sujet, chacune ouvre la page de ses réglages.
enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case profile
    case health
    case adaptation
    case session
    case equipment
    case run
    case sleep
    case notifications
    case display
    case about

    var id: String { rawValue }

    /// Le titre de l'entrée du sommaire et de la page.
    var title: String {
        switch self {
        case .profile: String(localized: "Mon profil", bundle: .module)
        case .health: String(localized: "Apple Santé", bundle: .module)
        case .adaptation: String(localized: "Adaptation", bundle: .module)
        case .session: String(localized: "Séance", bundle: .module)
        case .equipment: String(localized: "Matériel", bundle: .module)
        case .run: String(localized: "Course", bundle: .module)
        case .sleep: String(localized: "Sommeil", bundle: .module)
        case .notifications: String(localized: "Notifications", bundle: .module)
        case .display: String(localized: "Affichage", bundle: .module)
        case .about: String(localized: "À propos", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .profile: "person"
        case .health: "heart"
        case .adaptation: "arrow.triangle.2.circlepath"
        case .session: "timer"
        case .equipment: "dumbbell"
        case .run: "figure.run"
        case .sleep: "moon"
        case .notifications: "bell"
        case .display: "circle.lefthalf.filled"
        case .about: "info"
        }
    }

    /// L'identifiant d'accessibilité de l'entrée du sommaire, pour les tests d'interface : « settings.page.equipment ».
    var identifier: String { "settings.page.\(rawValue)" }

    /// Vrai quand la page se lit sans profil : « À propos » reste ouvert même quand les réglages n'ont pas pu être lus.
    var needsProfile: Bool { self != .about }

    /// Les réglages de la page, dans l'ordre de l'écran : ceux de ses sections.
    var settings: [SettingID] {
        switch self {
        case .profile: ProfileSettingsSection.settings
        case .health: HealthSettingsSection.settings
        case .adaptation: AdaptationSettingsSection.settings + [.antiInterferenceRules]
        case .session: SessionSettingsSection.settings
        case .equipment: EquipmentSettingsSections.settings
        case .run: RunSettingsSection.settings
        case .sleep: SleepSettingsSection.settings
        case .notifications: NotificationSettingsSection.settings
        case .display: DisplaySettingsSection.settings + TipsSettingsSection.settings
        case .about: AboutSettingsSection.settings + UsageStatisticsSection.settings
        }
    }

    /// La page où se trouve un réglage.
    static func page(of setting: SettingID) -> SettingsPage? {
        allCases.first { $0.settings.contains(setting) }
    }
}

/// Les groupes du sommaire : le profil et Apple Santé sans titre, puis « Entraînement » et « App ».
enum SettingsGroup: CaseIterable, Sendable {
    case personal
    case training
    case app

    /// `nil` : le premier groupe n'a pas de titre.
    var title: String? {
        switch self {
        case .personal: nil
        case .training: String(localized: "Entraînement", bundle: .module)
        case .app: String(localized: "App", bundle: .module)
        }
    }

    var pages: [SettingsPage] {
        switch self {
        case .personal: [.profile, .health]
        case .training: [.adaptation, .session, .equipment, .run]
        case .app: [.sleep, .notifications, .display, .about]
        }
    }
}

/// Chaque réglage (ou ligne d'information) des Paramètres. Chaque section déclare les siens (`settings`) ; un test vérifie que
/// chacun est sur une page et une seule.
enum SettingID: String, CaseIterable, Sendable {
    // Mon profil
    case firstName, birthDate, sex, trainingAge, height
    // Apple Santé
    case healthConnect, healthKinds, healthRefresh, noWatch, considerCycle
    // Adaptation
    case adaptationEnabled, antiInterferenceRules
    // Séance
    case autoWarmup, restFullScreen, defaultRest, restEndSound, countdownBeeps, recordSound
    // Matériel
    case barWeights, availablePlates, upperIncrement, lowerIncrement
    // Course
    case runAnnouncements
    // Sommeil
    case sleepGoal, weekdayWake, weekendWake, bedtimeReminder, bedtimeLead
    // Notifications
    case morningScore, morningDeadline, checkInReminder, checkInReminderTime, supplementReminders, restEndNotification,
         weekReviewReminder, weekReviewReminderTime
    // Affichage
    case appearance, theme, weightUnit, language, reviewTips
    // À propos
    case version, rateApp, licences, diagnostics, medicalNotice, usageStatistics
}
