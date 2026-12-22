import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// Tout ce dont l'accueil a besoin du dehors : le rafraîchisseur du jour (profil, programme, nuits, score), les séances enregistrées,
/// les exercices et les réglages de l'utilisateur, la séance en cours, le journal, le contenu et l'horloge.
public struct TodayEnvironment: Sendable {
    public var refresher: DayRefresher
    public var workouts: any WorkoutRepository
    public var userExercises: any UserExerciseRepository
    public var exerciseSettings: any ExerciseSettingsRepository
    public var activeSession: ActiveSessionService
    public var library: ContentLibrary
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// Les nuits du cache, pour l'écran Nuit ouvert depuis la tuile Sommeil.
    public var nights: NightDetailService
    /// La demande d'accès à Apple Santé, pour « Connecter Apple Santé » sur la bannière du check-in ; `nil` : la bannière ne
    /// l'offre pas.
    public var healthAccess: HealthAccess?
    /// Les autres entraînements d'Apple Santé, comptés dans le ratio de charge et la proposition de décharge ; `nil` : seules
    /// les séances comptent.
    public var activities: HealthActivities?
    /// Le rappel de check-in, replanifié après un check-in : celui du jour ne part plus. `nil` : pas de rappel.
    public var checkInReminders: CheckInReminderService?
    /// Le journal du soir : la carte « Hier soir » et le carnet. `nil` : ni carte ni carnet.
    public var journal: JournalService?
    /// Le planning, qui lit la séance d'hier à rattraper et la rattrape ; `nil` : pas de question sur la carte.
    public var planning: PlanningService?
    /// Les questions de rattrapage que l'utilisateur a écartées (« Garder »).
    public var catchUpDismissals: any CatchUpDismissals
    /// Les douleurs en cours d'année (#245) : « J'ai une douleur » et la question de suivi du matin. `nil` : ni l'un ni l'autre.
    public var pains: PainService?
    /// Les bilans de fin de bloc écartés (« Plus tard », #247).
    public var blockReviewDismissals: any BlockReviewDismissals
    /// Le cache des meilleurs segments des courses, d'où vient l'allure cible de la course du jour avec les sorties récentes ;
    /// `nil` : seules les sorties entières comptent.
    public var runEfforts: (any RunBestEffortStore)?
    /// Appelé après un check-in ou un ressenti enregistré : le score du jour a changé, la racine de l'app relit ses onglets
    /// (#207) ; rien par défaut.
    public var onDataChanged: DataChangeHandler
    /// Anonymous usage statistics: the day's score shown, "Why" opened, a check-in done (docs/analytics.md). None by default.
    public var analytics: any AnalyticsTracking

    public init(refresher: DayRefresher, workouts: any WorkoutRepository, userExercises: any UserExerciseRepository,
                exerciseSettings: any ExerciseSettingsRepository, activeSession: ActiveSessionService, library: ContentLibrary,
                calendar: Calendar, now: @escaping @Sendable () -> Date, nights: NightDetailService,
                healthAccess: HealthAccess? = nil, activities: HealthActivities? = nil,
                checkInReminders: CheckInReminderService? = nil, journal: JournalService? = nil,
                planning: PlanningService? = nil, catchUpDismissals: any CatchUpDismissals = InMemoryCatchUpDismissals(),
                pains: PainService? = nil, blockReviewDismissals: any BlockReviewDismissals = InMemoryBlockReviewDismissals(),
                runEfforts: (any RunBestEffortStore)? = nil, onDataChanged: @escaping DataChangeHandler = {},
                analytics: any AnalyticsTracking = NoAnalytics()) {
        self.refresher = refresher
        self.workouts = workouts
        self.userExercises = userExercises
        self.exerciseSettings = exerciseSettings
        self.activeSession = activeSession
        self.library = library
        self.calendar = calendar
        self.now = now
        self.nights = nights
        self.healthAccess = healthAccess
        self.activities = activities
        self.checkInReminders = checkInReminders
        self.journal = journal
        self.planning = planning
        self.catchUpDismissals = catchUpDismissals
        self.pains = pains
        self.blockReviewDismissals = blockReviewDismissals
        self.runEfforts = runEfforts
        self.onDataChanged = onDataChanged
        self.analytics = analytics
    }
}
