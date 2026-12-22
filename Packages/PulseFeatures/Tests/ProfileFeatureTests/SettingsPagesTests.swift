@testable import ProfileFeature
import Testing

/// Le rangement des Paramètres en pages : aucun réglage de l'ancienne page unique ne se perd, aucun n'est en double.
struct SettingsPagesTests {
    /// Les onze sections de l'ancien écran, dans leur ordre, avec leurs réglages.
    static let formerSections: [(title: String, settings: [SettingID])] = [
        ("Mon profil", [.firstName, .birthDate, .sex, .trainingAge, .height]),
        ("Apple Santé", [.healthConnect, .healthKinds, .healthRefresh, .noWatch, .considerCycle]),
        ("Moteur d'adaptation", [.adaptationEnabled, .upperIncrement, .lowerIncrement]),
        ("Règles anti-interférence", [.antiInterferenceRules]),
        ("Séance", [.autoWarmup, .restFullScreen, .defaultRest, .restEndSound, .countdownBeeps, .recordSound, .barWeights,
                    .availablePlates]),
        ("Course", [.runAnnouncements]),
        ("Affichage", [.appearance, .theme, .weightUnit, .language]),
        ("Astuces", [.reviewTips]),
        ("Sommeil", [.sleepGoal, .weekdayWake, .weekendWake, .bedtimeReminder, .bedtimeLead]),
        ("Notifications", [.morningScore, .morningDeadline, .checkInReminder, .checkInReminderTime, .supplementReminders,
                           .restEndNotification, .weekReviewReminder, .weekReviewReminderTime]),
        ("À propos", [.version, .rateApp, .licences, .diagnostics, .medicalNotice]),
        ("Confidentialité", [.usageStatistics])
    ]

    @Test func everyFormerSettingIsOnExactlyOnePage() {
        let former = Self.formerSections.flatMap(\.settings)
        #expect(Set(former).count == former.count, "L'ancienne liste ne cite aucun réglage deux fois")
        #expect(Set(former) == Set(SettingID.allCases), "Aucun réglage ajouté ni retiré")
        for setting in former {
            let pages = SettingsPage.allCases.filter { $0.settings.contains(setting) }
            #expect(pages.count == 1, "\(setting.rawValue) : \(pages.map(\.rawValue))")
        }
        let onPages = SettingsPage.allCases.flatMap(\.settings)
        #expect(onPages.count == former.count, "Aucune page ne cite un réglage deux fois")
        #expect(Set(onPages) == Set(former))
    }

    @Test func theSummaryListsEveryPageOnce() {
        let listed = SettingsGroup.allCases.flatMap(\.pages)
        #expect(listed == SettingsPage.allCases)
        #expect(SettingsGroup.allCases.map(\.title) == [nil, "Entraînement", "App"])
        #expect(SettingsPage.allCases.map(\.title) == ["Mon profil", "Apple Santé", "Adaptation", "Séance", "Matériel", "Course",
                                                       "Sommeil", "Notifications", "Affichage", "À propos"])
    }

    /// Les réglages qui ont changé de section : barres, disques et incréments sur « Matériel », les règles anti-interférence
    /// avec l'ajustement, les astuces dans « Affichage ».
    @Test func movedSettingsAreWhereTheSummarySaysTheyAre() {
        #expect(SettingsPage.equipment.settings == [.barWeights, .availablePlates, .upperIncrement, .lowerIncrement])
        #expect(SettingsPage.adaptation.settings == [.adaptationEnabled, .antiInterferenceRules])
        #expect(SettingsPage.session.settings == [.autoWarmup, .restFullScreen, .defaultRest, .restEndSound, .countdownBeeps,
                                                 .recordSound])
        #expect(SettingsPage.page(of: .reviewTips) == .display)
        #expect(SettingsPage.page(of: .checkInReminder) == .notifications)
        #expect(SettingsPage.page(of: .noWatch) == .health)
        #expect(SettingsPage.page(of: .diagnostics) == .about)
    }

    /// Les pages qui n'ont pas bougé reprennent leur ancienne section telle quelle, dans le même ordre.
    @Test func untouchedSectionsKeepTheirSettingsInOrder() {
        let former = Dictionary(uniqueKeysWithValues: Self.formerSections.map { ($0.title, $0.settings) })
        #expect(SettingsPage.profile.settings == former["Mon profil"])
        #expect(SettingsPage.health.settings == former["Apple Santé"])
        #expect(SettingsPage.run.settings == former["Course"])
        #expect(SettingsPage.sleep.settings == former["Sommeil"])
        #expect(SettingsPage.notifications.settings == former["Notifications"])
        #expect(SettingsPage.about.settings == (former["À propos"] ?? []) + (former["Confidentialité"] ?? []))
    }
}
