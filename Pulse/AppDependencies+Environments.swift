import Foundation
import LiveSessionFeature
import OnboardingFeature
import PlanningFeature
import ProfileFeature
import PulseDomain
import PulsePersistence
import PulseServices
import RunFeature
import StatsFeature
import SupplementsFeature
import TodayFeature
import TrainFeature

// MARK: - Environnements des fonctionnalités

extension AppDependencies {
    /// Les nuits lues dans la source Apple Santé, mises en cache dans le magasin : celles du passage du jour, avec le même
    /// stockage des fenêtres lues (#278). Une lecture complète faite à l'accueil (cache vide) les tient donc à jour.
    var nightHistory: NightHistory {
        refresher.nightHistory
    }

    func onboardingEnvironment() -> OnboardingEnvironment {
        OnboardingEnvironment(profiles: profiles, programs: programs, health: healthSource, nightHistory: nightHistory,
                              scores: scores, notifications: notifications, library: content, stepStore: onboardingSteps,
                              calendar: calendar, now: now, once: once, train: trainEnvironment(), analytics: analytics.tracker)
    }

    /// « Connecter Apple Santé » (Paramètres, bannière du check-in) : la demande d'accès de l'onboarding, retenue dans les mêmes
    /// préférences. Comme à la fin de l'onboarding, les observateurs lancés au démarrage, avant l'accès, sont relancés.
    var healthAccess: HealthAccess {
        let delivery = backgroundDelivery
        return HealthAccess(source: healthSource, cache: healthCache, once: once, afterRequest: { delivery?.restart() },
                            analytics: analytics.tracker)
    }

    /// Les autres entraînements d'Apple Santé (natation, HIIT, sport…), lus dans le cache : la charge de l'accueil et des Stats,
    /// et la grille d'assiduité. Ceux que Pulse a écrits ne comptent pas.
    var healthActivities: HealthActivities {
        HealthActivities(healthCache, profiles, calendar)
    }

    /// `onDataChanged` : ce que la racine fait quand un écran change des données que d'autres onglets affichent (un check-in ici ;
    /// une séance supprimée ou corrigée, un import Hevy dans les environnements qui suivent). Rien par défaut (onboarding, séance
    /// en direct, tests).
    func todayEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> TodayEnvironment {
        TodayEnvironment(refresher: refresher, workouts: workouts, userExercises: userExercises, exerciseSettings: exerciseSettings,
                         activeSession: liveSession, library: content, calendar: calendar, now: now,
                         nights: NightDetailService(cache: healthCache, profiles: profiles, calendar: calendar, now: now),
                         healthAccess: healthAccess, activities: healthActivities, checkInReminders: checkInReminders,
                         journal: journal(), planning: planning, catchUpDismissals: catchUpDismissals, pains: pains,
                         blockReviewDismissals: blockReviewDismissals, runEfforts: run.bestEfforts, onDataChanged: onDataChanged,
                         analytics: analytics.tracker)
    }

    /// Le seul chemin vers le journal du soir : la carte de l'accueil, le carnet et les écarts tags ↔ biométrie. Sans état :
    /// chaque environnement peut avoir le sien.
    func journal() -> JournalService {
        JournalService(journal: SwiftDataJournalRepository(modelContainer: container, calendar: calendar), recovery: recovery,
                       workouts: workouts, calendar: calendar, now: now)
    }

    func trainEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> TrainEnvironment {
        TrainEnvironment(profiles: profiles, programs: programs, recovery: recovery, workouts: workouts, userExercises: userExercises,
                         exerciseSettings: exerciseSettings, personalRecords: personalRecords, records: records,
                         importer: hevyImporter, library: content, activeSession: liveSession, scheduledDays: scheduledDays,
                         calendar: calendar, now: now, sessionPhotos: photos.sessions, runEfforts: run.bestEfforts,
                         onDataChanged: onDataChanged, pains: pains)
    }

    func planningEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> PlanningEnvironment {
        PlanningEnvironment(service: planning, train: trainEnvironment(onDataChanged: onDataChanged), calendar: calendar, now: now,
                            tracks: run.tracks)
    }

    /// Le service des statistiques ne garde rien (il relit les dépôts à chaque lecture) : on le construit ici, avec les dépôts de l'app.
    func statsEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> StatsEnvironment {
        let service = StatsService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recovery,
                                   records: personalRecords, userExercises: userExercises, library: content, calendar: calendar,
                                   now: now, runEfforts: run.bestEfforts, activities: healthActivities,
                                   exerciseSettings: exerciseSettings)
        return StatsEnvironment(service: service, train: trainEnvironment(onDataChanged: onDataChanged), calendar: calendar,
                                now: now,
                                nights: NightDetailService(cache: healthCache, profiles: profiles, calendar: calendar, now: now),
                                fitnessAge: fitnessAge(onAccessRequested: onDataChanged), weekReviews: weekReviews,
                                yearReview: yearReview())
    }

    /// Le bilan de l'année (« Ton année avec Pulse ») : il relit les dépôts à chaque ouverture, et la VO2 max d'Apple Santé pour
    /// l'âge de forme aux deux bouts de l'année, sans jamais demander l'accès.
    func yearReview() -> YearReviewService {
        YearReviewService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recovery,
                          userExercises: userExercises, library: content, calendar: calendar, now: now, fitnessAge: fitnessAge())
    }

    /// L'âge de forme : la VO2 max est lue à la demande par la source Apple Santé de l'app (le scénario en mode démo). Le bouton
    /// de la carte passe par la demande d'accès de l'app, qui porte sur tous les types lus et relance les observateurs : la carte
    /// l'appelle « Connecter Apple Santé » tant qu'Apple Santé n'a jamais été demandé, « Autoriser la VO2 max » ensuite. La
    /// demande passée, les onglets se relisent (`onAccessRequested`) : la bannière « Connecter Apple Santé » de l'accueil suit.
    func fitnessAge(onAccessRequested: @escaping DataChangeHandler = {}) -> FitnessAgeService {
        let access = healthAccess
        return FitnessAgeService(
            profiles: profiles, source: (healthSource as? any HealthFitnessSource) ?? UnavailableHealthSource(),
            healthWasRequested: { await access.wasRequested() },
            requestAccess: {
                try await access.request()
                await onAccessRequested()
            },
            calendar: calendar, now: now)
    }

    /// L'onglet Profil : le résumé et les pesées relisent les dépôts à chaque lecture, les réglages passent par le service partagé,
    /// et « Relire maintenant » lance le passage du jour comme un retour au premier plan. Les photos de corps arrivent avec leur
    /// authentification : sans elle, la ligne n'est pas proposée.
    func profileEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> ProfileEnvironment {
        let profile = ProfileService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recovery,
                                     records: personalRecords, userExercises: userExercises, library: content, calendar: calendar,
                                     now: now, runEfforts: run.bestEfforts)
        let refresher = refresher
        let notifications = notifications
        let bedtime = bedtimeReminderService
        return ProfileEnvironment(
            profile: profile, body: BodyService(measurements: bodyMeasurements, profiles: profiles, calendar: calendar, now: now),
            settings: settings, healthCache: healthCache, inspector: inspector, exporter: exporter, eraser: eraser,
            notificationStatus: notificationStatus,
            requestNotificationAuthorization: { await notifications.requestAuthorization() },
            refreshHealth: { _ = await refresher.refresh(origin: .foreground) },
            appVersion: Self.appVersion, privacyPolicyURL: Self.privacyPolicyURL, calendar: calendar, now: now,
            runPreferences: run.preferences, bodyPhotos: photos.body, ownerAuthentication: photos.ownerAuthentication,
            bodyPhotoLock: photos.bodyLock, bodyPhotoReminders: photos.reminders,
            train: trainEnvironment(onDataChanged: onDataChanged),
            sleepPlan: { await bedtime.plan() }, healthAccess: healthAccess, checkInReminders: checkInReminders,
            weekReviewReminders: weekReviewReminders, cloudSync: cloudSync, restSounds: restSounds, pains: pains,
            cycle: cycle, yearReview: yearReview(), analytics: analytics.tracker, analyticsPreferences: analytics.preferences)
    }

    /// « 1.0.2 (14) » : l'export et l'écran « À propos ».
    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
    }

    /// La politique de confidentialité, lue dans l'Info.plist (`PulsePrivacyPolicyURL`) ; `nil` tant que la clé est vide ou
    /// n'est pas une adresse web (M8 la remplit). La clé est traduite dans `InfoPlist.xcstrings` : la page française en français,
    /// `/en/privacy` dans les autres langues (#270). C'est la seule source de l'adresse.
    static var privacyPolicyURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "PulsePrivacyPolicyURL") as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host() != nil else { return nil }
        return url
    }

    /// L'écran en direct passe par le même service que l'accueil et l'onglet Séance ; il demande l'autorisation des notifications
    /// par l'autorisateur de l'app (une doublure accordée dans les modes des tests d'interface, refusée dans les tests).
    func liveSessionEnvironment() -> LiveSessionEnvironment {
        LiveSessionEnvironment(service: liveSession, train: trainEnvironment(), notifications: liveSessionNotifications,
                               supplements: supplementsEnvironment(), calendar: calendar, now: now, reviewPrompt: reviewPrompt,
                               once: once, soundPreferences: restSounds)
    }

    /// La demande de note au récap (au plus une par version, gardée dans `UserDefaults`) ; aucune dans les modes des tests
    /// d'interface (`-PulseStore`), où la fenêtre système gênerait.
    var reviewPrompt: ReviewPrompt? {
        guard !launch.storeInMemory, !launch.storeOnDisk else { return nil }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return ReviewPrompt(store: UserDefaultsReviewRequestStore(suiteName: nil), appVersion: version)
    }

    /// La course passe par le seul service de course de l'app. Elle ne démarre pas pendant une séance de musculation, que la
    /// racine lit dans la séance des onglets.
    func runEnvironment(isStrengthSessionActive: @escaping @MainActor () -> Bool) -> RunEnvironment {
        RunEnvironment(service: run.service, tracks: run.tracks, preferences: run.preferences,
                       isStrengthSessionActive: isStrengthSessionActive, now: now, calendar: calendar,
                       sessionPhotos: photos.sessions)
    }

    /// Les compléments demandent l'autorisation des notifications comme l'écran en direct : par l'autorisateur de l'app (une
    /// doublure dans les modes des tests d'interface et dans les tests). Une pesée ajoutée depuis le formulaire (dose selon le
    /// poids, #182) passe par le même service que l'écran Poids.
    func supplementsEnvironment() -> SupplementsEnvironment {
        SupplementsEnvironment(service: supplementService, notifications: liveSessionNotifications,
                               body: BodyService(measurements: bodyMeasurements, profiles: profiles, calendar: calendar, now: now),
                               calendar: calendar, now: now)
    }

    /// La saisie d'une séance passée (spec M4 §19.4) : un service à part, en mémoire, sans notification ni Live Activity, pour
    /// ne jamais toucher à la séance en direct. Un appel, un service : le coordinateur garde le sien.
    func pastSessionEnvironment() -> LiveSessionEnvironment {
        let service = ActiveSessionService.pastSessions(
            workouts: workouts, profiles: profiles, settings: exerciseSettings, userExercises: userExercises, records: records,
            library: content, calendar: calendar, now: now, health: liveSession.health, analytics: analytics.tracker)
        return LiveSessionEnvironment(service: service, train: trainEnvironment(), notifications: liveSessionNotifications,
                                      calendar: calendar, now: now)
    }
}

extension HealthActivities {
    /// Les autres entraînements d'Apple Santé lus par l'app : ceux qu'elle a elle-même écrits (son identifiant) ne comptent pas.
    init(_ cache: any HealthSampleCache, _ profiles: any ProfileRepository, _ calendar: Calendar) {
        self.init(cache: cache, profiles: profiles, calendar: calendar, ownBundleIdentifier: Bundle.main.bundleIdentifier)
    }
}
