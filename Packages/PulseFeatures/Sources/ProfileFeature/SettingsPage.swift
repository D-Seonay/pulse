import Foundation

/// The Settings pages, in index order: one entry per topic, each opens the page of its settings.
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

    /// The title of the index entry and of the page.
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

    /// The accessibility identifier of the index entry, for UI tests: « settings.page.equipment ».
    var identifier: String { "settings.page.\(rawValue)" }

    /// True when the page reads without a profile: « À propos » stays open even when the settings could not be read.
    var needsProfile: Bool { self != .about }

    /// The page's settings, in screen order: those of its sections.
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

    /// The page where a setting is.
    static func page(of setting: SettingID) -> SettingsPage? {
        allCases.first { $0.settings.contains(setting) }
    }
}

/// The index groups: the profile and Apple Health with no title, then « Entraînement » and « App ».
enum SettingsGroup: CaseIterable, Sendable {
    case personal
    case training
    case app

    /// `nil`: the first group has no title.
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

/// Each setting (or info row) in Settings. Each section declares its own (`settings`); a test checks that each one is on
/// one page and only one.
enum SettingID: String, CaseIterable, Sendable {
    // My profile
    case firstName, birthDate, sex, trainingAge, height
    // Apple Health
    case healthConnect, healthKinds, healthRefresh, noWatch, considerCycle
    // Adaptation
    case adaptationEnabled, antiInterferenceRules
    // Session
    case autoWarmup, restFullScreen, defaultRest, restEndSound, countdownBeeps, recordSound
    // Equipment
    case barWeights, availablePlates, upperIncrement, lowerIncrement
    // Run
    case runAnnouncements
    // Sleep
    case sleepGoal, weekdayWake, weekendWake, bedtimeReminder, bedtimeLead
    // Notifications
    case morningScore, morningDeadline, checkInReminder, checkInReminderTime, supplementReminders, restEndNotification,
         weekReviewReminder, weekReviewReminderTime
    // Display
    case appearance, theme, weightUnit, language, reviewTips
    // About
    case version, rateApp, licences, diagnostics, medicalNotice, usageStatistics
}
