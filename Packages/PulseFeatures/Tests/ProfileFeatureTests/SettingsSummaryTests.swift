import Foundation
@testable import ProfileFeature
import PulseDesignSystem
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

/// Les résumés du sommaire des Paramètres : chaque entrée, ses états vides, les unités et l'anglais.
struct SettingsSummaryTests {
    let calendar = ProfileTestClock.calendar
    let today = ProfileTestClock.date(2026, 12, 7, hour: 12)
    let kilos = PulseUnits(weightUnit: .kg, measurementSystem: .metric)
    let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .us)

    func profile(_ change: (inout UserProfile) -> Void = { _ in }) -> UserProfile {
        var profile = UserProfile(createdAt: today, updatedAt: today)
        change(&profile)
        return profile
    }

    // MARK: Mon profil

    @Test func profileShowsWhatIsFilledIn() {
        let full = profile {
            $0.firstName = "Mathéo"
            $0.birthDate = ProfileTestClock.date(1998, 3, 14, hour: 9)
            $0.heightCm = 180
        }
        let line = SettingsSummary.profile(full, units: kilos, calendar: calendar, today: today)
        #expect(line.text == "Mathéo · 28 ans · 1,80 m")
        #expect(line.spoken == "Mathéo, 28 ans, 180 centimètres")

        let nameOnly = SettingsSummary.profile(profile { $0.firstName = " Mathéo " }, units: kilos, calendar: calendar, today: today)
        #expect(nameOnly.text == "Mathéo")
        let heightOnly = SettingsSummary.profile(profile { $0.heightCm = 178 }, units: kilos, calendar: calendar, today: today)
        #expect(heightOnly.text == "1,78 m")
        #expect(heightOnly.spoken == "178 centimètres")
    }

    @Test func emptyProfileAsksToBeFilledIn() {
        let line = SettingsSummary.profile(profile(), units: kilos, calendar: calendar, today: today)
        #expect(line == SettingsSummaryLine("À renseigner"))
        let blank = SettingsSummary.profile(profile { $0.firstName = "  " }, units: kilos, calendar: calendar, today: today)
        #expect(blank.text == "À renseigner")
    }

    @Test func ageTakesTheSingularAndWaitsForTheBirthday() {
        let baby = profile { $0.birthDate = ProfileTestClock.date(2025, 6, 1, hour: 9) }
        #expect(SettingsSummary.profile(baby, units: kilos, calendar: calendar, today: today).text == "1 an")
        // L'anniversaire est le 24 décembre : encore 27 ans le 7.
        let beforeBirthday = profile { $0.birthDate = ProfileTestClock.date(1998, 12, 24, hour: 9) }
        #expect(SettingsSummary.profile(beforeBirthday, units: kilos, calendar: calendar, today: today).text == "27 ans")
    }

    @Test func heightIsInFeetAndInchesWhereTheRegionUsesThem() {
        let line = SettingsSummary.height(180, units: pounds)
        #expect(line.text == "5 pi 11 po")
        #expect(line.spoken == "5 pieds, 11 pouces")
        #expect(SettingsSummary.height(155, units: pounds).spoken == "5 pieds, 1 pouce")
    }

    // MARK: Apple Santé

    @Test func healthTellsWhenTheLastDataArrived() {
        let ago = { (seconds: TimeInterval) in
            SettingsSummary.health(accessRequested: true, lastRead: today.addingTimeInterval(-seconds), now: today)
        }
        #expect(ago(20).text == "Dernière donnée reçue à l'instant")
        #expect(ago(60).text == "Dernière donnée reçue il y a 1 min")
        #expect(ago(60).spoken == "Dernière donnée reçue il y a 1 minute")
        #expect(ago(12 * 60).spoken == "Dernière donnée reçue il y a 12 minutes")
        #expect(ago(2 * 3_600 + 300).text == "Dernière donnée reçue il y a 2 h")
        #expect(ago(2 * 3_600 + 300).spoken == "Dernière donnée reçue il y a 2 heures")
        #expect(ago(3_600).spoken == "Dernière donnée reçue il y a 1 heure")
        #expect(ago(47 * 3_600).text == "Dernière donnée reçue il y a 47 h")
        #expect(ago(3 * 86_400).text == "Dernière donnée reçue il y a 3 j")
        #expect(ago(3 * 86_400).spoken == "Dernière donnée reçue il y a 3 jours")
        // Une donnée datée d'après maintenant (horloge décalée) ne donne pas une durée négative.
        #expect(ago(-600).text == "Dernière donnée reçue à l'instant")
    }

    @Test func healthWithoutDataOrAccess() {
        #expect(SettingsSummary.health(accessRequested: true, lastRead: nil, now: today).text == "Jamais de donnée reçue")
        #expect(SettingsSummary.health(accessRequested: false, lastRead: nil, now: today).text == "Non connecté")
        // Sans demande d'accès, une vieille donnée du cache ne dit pas « connecté ».
        #expect(SettingsSummary.health(accessRequested: false, lastRead: today, now: today).text == "Non connecté")
    }

    // MARK: Entraînement

    @Test func adaptationCountsTheActiveRules() {
        #expect(SettingsSummary.adaptation(profile()).text == "Séances ajustées · 3 règles actives")
        #expect(SettingsSummary.adaptation(profile()).spoken == "Séances ajustées, 3 règles actives")
        let one = profile { $0.antiInterferenceRulesDisabled = [.sameDayOrdering, .fullRestDay] }
        #expect(SettingsSummary.adaptation(one).text == "Séances ajustées · 1 règle active")
        let none = profile { $0.antiInterferenceRulesDisabled = AntiInterferenceRule.allCases }
        #expect(SettingsSummary.adaptation(none).text == "Séances ajustées · aucune règle active")
        // Une règle notée deux fois ne compte qu'une fois.
        let twice = profile { $0.antiInterferenceRulesDisabled = [.fullRestDay, .fullRestDay] }
        #expect(SettingsSummary.adaptation(twice).text == "Séances ajustées · 2 règles actives")
        #expect(SettingsSummary.adaptation(profile { $0.adaptationEnabled = false }).text == "Ajustement désactivé")
    }

    @Test func sessionGivesTheRestAndTheWarmup() {
        let line = SettingsSummary.session(profile())
        #expect(line.text == "Repos 1 min 30 · échauffement auto")
        #expect(line.spoken == "Repos 1 minute 30, échauffement automatique")
        let other = SettingsSummary.session(profile {
            $0.defaultRestSeconds = 120
            $0.autoWarmupEnabled = false
        })
        #expect(other.text == "Repos 2 min · sans échauffement auto")
        #expect(other.spoken == "Repos 2 minutes, sans échauffement automatique")
    }

    @Test func equipmentGivesTheBarAndThePlates() {
        let line = SettingsSummary.equipment(profile(), units: kilos)
        #expect(line.text == "Barre 20 kg · 7 disques")
        #expect(line.spoken == "Barre 20 kilos, 7 disques")
        let one = SettingsSummary.equipment(profile { $0.availablePlatesKg = [20] }, units: kilos)
        #expect(one.text == "Barre 20 kg · 1 disque")
        let none = SettingsSummary.equipment(profile {
            $0.barWeightKg = 17.5
            $0.availablePlatesKg = []
        }, units: kilos)
        #expect(none.text == "Barre 17,5 kg · aucun disque")
        #expect(none.spoken == "Barre 17,5 kilos, aucun disque")
    }

    @Test func equipmentFollowsPounds() {
        var inPounds = profile()
        WeightUnitDefaults.switchUnit(of: &inPounds, to: .lb)
        let line = SettingsSummary.equipment(inPounds, units: pounds)
        #expect(line.text == "Barre 45 lb · \(inPounds.availablePlatesKg.count) disques")
        #expect(line.spoken.hasPrefix("Barre 45 livres, "))
    }

    @Test func runTellsWhetherAnnouncementsAreOn() {
        #expect(SettingsSummary.run(announcesKilometres: true).text == "Annonces vocales activées")
        #expect(SettingsSummary.run(announcesKilometres: false).text == "Annonces vocales désactivées")
    }

    // MARK: App

    @Test func sleepGivesTheGoalAndTheAdvisedBedtime() {
        let line = SettingsSummary.sleep(profile { $0.sleepGoalMinutes = 480 }, weekdayBedtimeMinutes: 22 * 60 + 45)
        #expect(line.text == "Objectif 8 h · coucher conseillé 22:45")
        #expect(line.spoken == "Objectif 8 heures, coucher conseillé 22 heures 45")
        let half = SettingsSummary.sleep(profile { $0.sleepGoalMinutes = 450 }, weekdayBedtimeMinutes: nil)
        #expect(half.text == "Objectif 7 h 30")
        #expect(half.spoken == "Objectif 7 heures 30 minutes")
    }

    @Test func notificationsListTheOnesThatAreOn() {
        let all = SettingsSummary.notifications(profile(), checkInReminder: CheckInReminderSettings(enabled: true))
        #expect(all.text == "Score du matin, check-in, compléments, fin de repos")
        // Sans rappel de check-in offert par l'app, ou éteint, il n'est pas cité.
        #expect(SettingsSummary.notifications(profile(), checkInReminder: nil).text == "Score du matin, compléments, fin de repos")
        let some = SettingsSummary.notifications(profile { $0.morningScoreNotification = false },
                                                 checkInReminder: CheckInReminderSettings(enabled: false))
        #expect(some.text == "Compléments, fin de repos")
        let none = SettingsSummary.notifications(profile {
            $0.morningScoreNotification = false
            $0.supplementRemindersEnabled = false
            $0.restTimerNotificationEnabled = false
        }, checkInReminder: nil)
        #expect(none.text == "Aucune")
        // Le bilan de la semaine vient en dernier, seulement allumé.
        let review = SettingsSummary.notifications(profile(), checkInReminder: nil,
                                                   weekReviewReminder: WeekReviewReminderSettings(enabled: true))
        #expect(review.text == "Score du matin, compléments, fin de repos, bilan de la semaine")
        #expect(SettingsSummary.notifications(profile(), checkInReminder: nil,
                                              weekReviewReminder: WeekReviewReminderSettings(enabled: false)).text
            == "Score du matin, compléments, fin de repos")
    }

    @Test func displayGivesAppearanceThemeUnitAndLanguage() {
        let line = SettingsSummary.display(profile(), languageName: "Français")
        #expect(line.text == "Clair · Ivoire · kg · Français")
        #expect(line.spoken == "Clair, Ivoire, kilos, Français")
        let other = SettingsSummary.display(profile {
            $0.appearance = .system
            $0.theme = .amethyst
            $0.weightUnit = .lb
        }, languageName: "Français")
        #expect(other.text == "Système · Acier · lb · Français")
        #expect(other.spoken == "Système, Acier, livres, Français")
    }

    @Test func aboutGivesTheVersion() {
        #expect(SettingsSummary.about(appVersion: "1.0.7 (10)").text == "Version 1.0.7 (10)")
    }

    // MARK: Anglais

    @Test func summariesAreInEnglish() {
        let full = profile {
            $0.firstName = "Mathéo"
            $0.birthDate = ProfileTestClock.date(1998, 3, 14, hour: 9)
            $0.heightCm = 180
        }
        AppLanguage.inEnglish {
            let american = PulseUnits(weightUnit: .lb, measurementSystem: .us)
            #expect(SettingsSummary.profile(full, units: american, calendar: calendar, today: today).text
                == "Mathéo · 28 years · 5 ft 11 in")
            #expect(SettingsSummary.profile(full, units: american, calendar: calendar, today: today).spoken
                == "Mathéo, 28 years, 5 feet, 11 inches")
            let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric)
            #expect(SettingsSummary.height(180, units: metric).text == "1.80 m")
            #expect(SettingsSummary.profile(profile(), units: metric, calendar: calendar, today: today).text == "Not set yet")
            #expect(SettingsSummary.health(accessRequested: true, lastRead: today.addingTimeInterval(-7_200), now: today).text
                == "Last data received 2 h ago")
            #expect(SettingsSummary.health(accessRequested: true, lastRead: today.addingTimeInterval(-3_600), now: today).spoken
                == "Last data received 1 hour ago")
            #expect(SettingsSummary.health(accessRequested: true, lastRead: nil, now: today).text == "No data received yet")
            #expect(SettingsSummary.health(accessRequested: false, lastRead: nil, now: today).text == "Not connected")
            #expect(SettingsSummary.adaptation(profile()).text == "Workouts adjusted · 3 active rules")
            let one = profile { $0.antiInterferenceRulesDisabled = [.sameDayOrdering, .fullRestDay] }
            #expect(SettingsSummary.adaptation(one).text == "Workouts adjusted · 1 active rule")
            #expect(SettingsSummary.adaptation(profile { $0.adaptationEnabled = false }).text == "Adjustment off")
            #expect(SettingsSummary.session(profile()).text == "Rest \(PulseFormat.restDuration(seconds: 90)) · auto warm-up")
            #expect(SettingsSummary.session(profile { $0.autoWarmupEnabled = false }).spoken == "Rest 1 minute 30, no automatic warm-up")
            #expect(SettingsSummary.equipment(profile(), units: metric).text == "Bar 20 kg · 7 plates")
            #expect(SettingsSummary.equipment(profile { $0.availablePlatesKg = [20] }, units: metric).spoken
                == "Bar \(PulseSpoken.kilos(20, units: metric)), 1 plate")
            #expect(SettingsSummary.run(announcesKilometres: true).text == "Voice announcements on")
            #expect(SettingsSummary.sleep(profile { $0.sleepGoalMinutes = 480 }, weekdayBedtimeMinutes: 22 * 60 + 45).text
                == "Goal \(ProfileText.sleepGoal(minutes: 480)) · suggested bedtime \(SleepPlan.clockText(minutes: 22 * 60 + 45))")
            #expect(SleepPlan.clockText(minutes: 22 * 60 + 45).hasPrefix("10:45"))
            #expect(SettingsSummary.notifications(profile(), checkInReminder: nil).text == "Morning score, supplements, end of rest")
            #expect(SettingsSummary.notifications(profile { $0.morningScoreNotification = false
                $0.supplementRemindersEnabled = false
                $0.restTimerNotificationEnabled = false
            }, checkInReminder: nil).text == "None")
            #expect(SettingsSummary.display(profile(), languageName: "English").text == "Light · Ivory · kg · English")
            #expect(SettingsSummary.about(appVersion: "1.0.7").text == "Version 1.0.7")
        }
    }

    // MARK: VoiceOver

    @Test func anEntryIsReadAsOneElement() {
        let line = SettingsSummary.equipment(profile(), units: kilos)
        #expect(SettingsEntryRow.spoken(page: .equipment, summary: line) == "Matériel, Barre 20 kilos, 7 disques")
    }
}
