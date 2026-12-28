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

// MARK: - Feature environments

extension AppDependencies {
    /// The nights read from the Apple Health source, cached in the store: those of the day's pass, with the same
    /// storage of the read windows (#278). A full read done on the Today tab (empty cache) therefore keeps them up to date.
    var nightHistory: NightHistory {
        refresher.nightHistory
    }

    func onboardingEnvironment() -> OnboardingEnvironment {
        OnboardingEnvironment(profiles: profiles, programs: programs, health: healthSource, nightHistory: nightHistory,
                              scores: scores, notifications: notifications, library: content, stepStore: onboardingSteps,
                              calendar: calendar, now: now, once: once, train: trainEnvironment(), analytics: analytics.tracker)
    }

    /// « Connecter Apple Santé » (Settings, check-in banner): the onboarding access request, kept in the same
    /// preferences. As at the end of onboarding, the observers started at launch, before access, are restarted.
    var healthAccess: HealthAccess {
        let delivery = backgroundDelivery
        return HealthAccess(source: healthSource, cache: healthCache, once: once, afterRequest: { delivery?.restart() },
                            analytics: analytics.tracker)
    }

    /// The other Apple Health workouts (swimming, HIIT, sports…), read from the cache: the load on the Today tab and Stats,
    /// and the attendance grid. Those Pulse wrote do not count.
    var healthActivities: HealthActivities {
        HealthActivities(healthCache, profiles, calendar)
    }

    /// `onDataChanged`: what the root does when a screen changes data that other tabs display (a check-in here;
    /// a deleted or corrected session, a Hevy import in the environments below). Nothing by default (onboarding, live
    /// session, tests).
    func todayEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> TodayEnvironment {
        TodayEnvironment(refresher: refresher, workouts: workouts, userExercises: userExercises, exerciseSettings: exerciseSettings,
                         activeSession: liveSession, library: content, calendar: calendar, now: now,
                         nights: NightDetailService(cache: healthCache, profiles: profiles, calendar: calendar, now: now),
                         healthAccess: healthAccess, activities: healthActivities, checkInReminders: checkInReminders,
                         journal: journal(), planning: planning, catchUpDismissals: catchUpDismissals, pains: pains,
                         blockReviewDismissals: blockReviewDismissals, runEfforts: run.bestEfforts, onDataChanged: onDataChanged,
                         analytics: analytics.tracker)
    }

    /// The only path to the evening journal: the Today card, the log and the tag ↔ biometrics gaps. Stateless:
    /// each environment can have its own.
    func journal() -> JournalService {
        JournalService(journal: SwiftDataJournalRepository(modelContainer: container, calendar: calendar), recovery: recovery,
                       workouts: workouts, calendar: calendar, now: now)
    }

    func trainEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> TrainEnvironment {
        TrainEnvironment(profiles: profiles, programs: programs, recovery: recovery, workouts: workouts, userExercises: userExercises,
                         exerciseSettings: exerciseSettings, personalRecords: personalRecords, records: records,
                         importer: hevyImporter, library: content, activeSession: liveSession, scheduledDays: scheduledDays,
                         calendar: calendar, now: now, sessionPhotos: photos.sessions, runEfforts: run.bestEfforts,
                         onDataChanged: onDataChanged, pains: pains, analytics: analytics.tracker)
    }

    func planningEnvironment(onDataChanged: @escaping DataChangeHandler = {}) -> PlanningEnvironment {
        PlanningEnvironment(service: planning, train: trainEnvironment(onDataChanged: onDataChanged), calendar: calendar, now: now,
                            tracks: run.tracks)
    }

    /// The stats service keeps nothing (it rereads the repositories on each read): it is built here, with the app's repositories.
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

    /// The year recap (« Ton année avec Pulse »): it rereads the repositories on each open, and Apple Health VO2 max for
    /// the fitness age at both ends of the year, without ever asking for access.
    func yearReview() -> YearReviewService {
        YearReviewService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recovery,
                          userExercises: userExercises, library: content, calendar: calendar, now: now, fitnessAge: fitnessAge())
    }

    /// Fitness age: VO2 max is read on demand by the app's Apple Health source (the scenario in demo mode). The card's
    /// button goes through the app's access request, which covers all the types read and restarts the observers: the card
    /// calls it « Connecter Apple Santé » as long as Apple Health was never requested, « Autoriser la VO2 max » after that. Once
    /// the request is made, the tabs reread (`onAccessRequested`): the Today tab's « Connecter Apple Santé » banner follows.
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

    /// The Profile tab: the summary and the weigh-ins reread the repositories on each read, the settings go through the
    /// shared service, and « Relire maintenant » starts the day's pass like a return to the foreground. Body photos arrive
    /// with their authentication: without it, the row is not offered.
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

    /// « 1.0.2 (14) »: the export and the « À propos » screen.
    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
    }

    /// The privacy policy, read from the Info.plist (`PulsePrivacyPolicyURL`); `nil` while the key is empty or
    /// is not a web address (M8 fills it in). The key is translated in `InfoPlist.xcstrings`: the French page in French,
    /// `/en/privacy` in other languages (#270). This is the only source of the address.
    static var privacyPolicyURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "PulsePrivacyPolicyURL") as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host() != nil else { return nil }
        return url
    }

    /// The live screen goes through the same service as the Today tab and the Session tab; it asks for notification
    /// permission through the app's authorizer (a granted fake in the UI test modes, denied in tests).
    func liveSessionEnvironment() -> LiveSessionEnvironment {
        LiveSessionEnvironment(service: liveSession, train: trainEnvironment(), notifications: liveSessionNotifications,
                               supplements: supplementsEnvironment(), calendar: calendar, now: now, reviewPrompt: reviewPrompt,
                               once: once, soundPreferences: restSounds)
    }

    /// The rating request at the recap (at most one per version, kept in `UserDefaults`); none in the UI test modes
    /// (`-PulseStore`), where the system dialog would get in the way.
    var reviewPrompt: ReviewPrompt? {
        guard !launch.storeInMemory, !launch.storeOnDisk else { return nil }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return ReviewPrompt(store: UserDefaultsReviewRequestStore(suiteName: nil), appVersion: version)
    }

    /// The run goes through the app's single run service. It does not start during a strength session, which the
    /// root reads from the tabs' session.
    func runEnvironment(isStrengthSessionActive: @escaping @MainActor () -> Bool) -> RunEnvironment {
        RunEnvironment(service: run.service, tracks: run.tracks, preferences: run.preferences,
                       isStrengthSessionActive: isStrengthSessionActive, now: now, calendar: calendar,
                       sessionPhotos: photos.sessions)
    }

    /// Supplements ask for notification permission like the live screen: through the app's authorizer (a fake in the UI
    /// test modes and in tests). A weigh-in added from the form (dose by weight, #182) goes through the same service as
    /// the Weight screen.
    func supplementsEnvironment() -> SupplementsEnvironment {
        SupplementsEnvironment(service: supplementService, notifications: liveSessionNotifications,
                               body: BodyService(measurements: bodyMeasurements, profiles: profiles, calendar: calendar, now: now),
                               calendar: calendar, now: now)
    }

    /// Entering a past session (spec M4 §19.4): a separate, in-memory service, with no notification or Live Activity, so
    /// as never to touch the live session. One call, one service: the coordinator keeps its own.
    func pastSessionEnvironment() -> LiveSessionEnvironment {
        let service = ActiveSessionService.pastSessions(
            workouts: workouts, profiles: profiles, settings: exerciseSettings, userExercises: userExercises, records: records,
            library: content, calendar: calendar, now: now, health: liveSession.health, analytics: analytics.tracker)
        return LiveSessionEnvironment(service: service, train: trainEnvironment(), notifications: liveSessionNotifications,
                                      calendar: calendar, now: now)
    }
}

extension HealthActivities {
    /// The other Apple Health workouts read by the app: those it wrote itself (its identifier) do not count.
    init(_ cache: any HealthSampleCache, _ profiles: any ProfileRepository, _ calendar: Calendar) {
        self.init(cache: cache, profiles: profiles, calendar: calendar, ownBundleIdentifier: Bundle.main.bundleIdentifier)
    }
}
