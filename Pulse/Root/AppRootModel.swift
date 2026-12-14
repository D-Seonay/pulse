import Foundation
import LiveSessionFeature
import Observation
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

/// Où l'app en est : chargement du profil, onboarding, ou onglets. Chaque entrée dans une destination repart d'un modèle neuf.
@MainActor
@Observable
final class AppRootModel {
    enum Destination: Equatable {
        case loading
        case onboarding
        case main
        /// Le stockage n'a pas pu être ouvert ou lu : un écran qui le dit, à la place de l'onboarding.
        case storageUnavailable
    }

    private(set) var destination: Destination = .loading
    /// Le profil enregistré, lu au chargement et réécrit par les réglages ; il donne l'ambiance, l'apparence et l'unité de poids
    /// de l'app.
    private(set) var profile: UserProfile? {
        didSet {
            if let unit = profile?.weightUnit { SharedWeightUnit.apply(unit) }
        }
    }
    private(set) var onboarding: OnboardingModel?
    private(set) var today: TodayModel?
    private(set) var train: TrainModel?
    /// L'onglet Planning : la semaine datée, la série et le mois.
    private(set) var planning: PlanningModel?
    /// L'onglet Stats : la charge, la biométrie, les muscles, l'assiduité et les records de la période.
    private(set) var stats: StatsModel?
    /// L'onglet Profil : le résumé, le poids, les réglages et les données stockées.
    private(set) var profileModel: ProfileModel?
    /// La séance en direct des onglets : le bandeau « Reprendre la séance » et l'écran en plein écran.
    private(set) var liveSession: LiveSessionCoordinator?
    /// La course des onglets : l'écran de course en plein écran, le bandeau « Reprendre la course » et les alertes de reprise et
    /// d'oubli.
    private(set) var run: RunCoordinator?
    /// La saisie d'une séance passée, à côté de la séance en direct.
    private(set) var pastSession: PastSessionCoordinator?
    /// Les compléments du jour, partagés par la carte de l'accueil et l'écran Compléments (accueil et profil).
    private(set) var supplements: SupplementsModel?

    let dependencies: AppDependencies
    /// Les boutons de la Live Activity relisent la séance des onglets ; `nil` dans les tests.
    private let sessionIntents: SessionIntentWiring?
    /// Décide si un retour au premier plan relit les onglets : jour changé, donnée changée, ou dernière relecture trop vieille.
    @ObservationIgnored private var reloadGate = ActivationReloadGate()
    /// Les relectures des onglets faites par un retour au premier plan, pour les tests.
    @ObservationIgnored private(set) var activationReloads = 0
    /// Prévient la porte d'un enregistrement SwiftData, d'un import iCloud ou d'un changement de fuseau.
    @ObservationIgnored private var changeObserver: DataChangeObserver?
    /// L'apparence retenue au dernier lancement, montrée le temps de lire le profil.
    @ObservationIgnored private let launchAppearance: Appearance
    /// La relecture des onglets demandée par un écran qui a changé des données ; une à la fois (#207).
    @ObservationIgnored private lazy var tabsReload = CoalescedReload { [weak self] in await self?.reloadAfterDataChange() }
    /// Les relectures des onglets faites après un changement de données dans un écran, pour les tests.
    @ObservationIgnored private(set) var dataChangeReloads = 0
    /// Le dernier recalcul complet des records lancé en tâche de fond, pour les tests.
    @ObservationIgnored private(set) var recordsRepairTask: Task<Bool, Never>?

    /// `changes` : le centre de notifications observé ; un centre à part dans les tests, que les enregistrements des autres tests
    /// ne touchent pas. `launchAppearance` : l'apparence à montrer avant que le profil ne soit lu.
    init(dependencies: AppDependencies, sessionIntents: SessionIntentWiring? = nil, changes: NotificationCenter = .default,
         launchAppearance: Appearance = .light) {
        self.dependencies = dependencies
        self.sessionIntents = sessionIntents
        self.launchAppearance = launchAppearance
        // L'historique persistant dit ce que chaque import iCloud a touché : seuls les imports de séances refont les records (#275).
        let imports = dependencies.cloudImports
        changeObserver = DataChangeObserver(
            center: changes, importedEntities: { try await imports.importedEntityNames() },
            onChange: { [weak self] kind in Task { @MainActor in self?.noteDataChange(kind) } })
    }

    /// Une donnée a changé hors des écrans (passage du jour en arrière-plan, action d'une notification, autre appareil, fuseau) :
    /// le prochain retour au premier plan relit les onglets. Un import iCloud ou un changement de fuseau arrivé pendant une
    /// relecture compte encore ; un enregistrement arrivé pendant une relecture est le sien.
    func noteDataChange(_ kind: DataChangeObserver.Kind = .external(affectsRecords: true)) {
        switch kind {
        case .save: reloadGate.noteSave()
        case let .external(affectsRecords):
            reloadGate.noteExternalChange()
            // Un import iCloud a apporté des séances, des séries ou des records : les records sont refaits en entier au prochain
            // passage (#214). Un import sans séance et un changement de fuseau n'y touchent pas (#275).
            guard affectsRecords else { return }
            let repair = dependencies.recordsRepair
            Task { await repair.noteExternalChange() }
        }
    }

    var theme: Theme {
        profile?.theme ?? .amber
    }

    /// L'apparence du profil. Le temps de le lire, celle retenue au dernier lancement : un profil en sombre ne s'ouvre pas sur
    /// un éclair clair (#208). Clair sans profil une fois la lecture faite (onboarding, stockage indisponible).
    var appearance: Appearance {
        if let profile { return profile.appearance }
        return destination == .loading ? launchAppearance : .light
    }

    /// La silhouette des cartes musculaires : celle du sexe du profil, de femme sans profil ou pour « Autre ».
    var muscleMapFigure: MuscleMapFigure {
        MuscleMapFigure(sex: profile?.sex ?? .unspecified)
    }

    func load() async {
        #if DEBUG
        await dependencies.applyLaunchSeed()
        #endif
        await start()
    }

    /// Vrai quand le magasin est ouvert mais que la lecture a échoué : relire peut suffire. Faux quand l'app tourne sur le
    /// magasin de secours en mémoire, que seule une relance de l'app remplace.
    var canRetryStorage: Bool {
        dependencies.storeError == nil
    }

    /// « Réessayer » de l'écran de stockage indisponible.
    func retryStorage() async {
        await start()
    }

    private func start() async {
        await resolve()
        // Sans stockage, aucune séance en cours n'est lisible : fermer les Live Activities « orphelines » couperait une vraie séance.
        guard destination != .storageUnavailable else { return }
        await refreshLiveSession()
        await run?.refresh()
        await refreshSupplementReminders()
        await noteImportsSinceLastLaunch()
        repairRecords()
    }

    /// Un import iCloud fait app fermée ou en arrière-plan, avant que la racine n'observe, n'a prévenu personne : la lecture de
    /// l'historique depuis le jeton retenu le retrouve, et le recalcul des records qui suit en tient compte (#275).
    private func noteImportsSinceLastLaunch() async {
        guard destination == .main, let kind = await changeObserver?.importsSinceLastRead(),
              kind == .external(affectsRecords: true) else { return }
        await dependencies.recordsRepair.noteExternalChange()
    }

    /// Le recalcul complet des records, une fois par version de l'app ou après un import iCloud (#214), en tâche de fond : il
    /// ne retient ni le lancement ni l'écran. Sans profil terminé, il n'y a pas d'historique à refaire.
    private func repairRecords() {
        guard destination == .main else { return }
        let repair = dependencies.recordsRepair
        recordsRepairTask = Task.detached(priority: .utility) { await repair.runIfNeeded() }
    }

    /// Au retour au premier plan : toujours la séance en cours et la course (les boutons de la Live Activity ont pu les changer).
    /// Les onglets ne sont relus que si le jour a changé, si une donnée a changé hors des écrans, ou si la dernière relecture a
    /// plus de dix minutes : deux retours rapprochés (centre de notifications, widget) ne relisent qu'une fois.
    func becameActive(at date: Date? = nil) async {
        // L'accès à Apple Santé a pu être accordé dans Réglages pendant que l'app était en arrière-plan.
        dependencies.backgroundDelivery?.restartIfStopped()
        guard destination == .main, let today else { return }
        repairRecords()
        await refreshLiveSession()
        // Une course interrompue à proposer, ou une course rattachée dont l'écran se rouvre.
        await run?.refresh()
        let start = date ?? dependencies.now()
        guard reloadGate.beginReload(at: start, calendar: dependencies.calendar) else { return }
        await reloadTabs(today: today)
        reloadGate.endReload(at: start)
        activationReloads += 1
    }

    /// « Aujourd'hui », puis « Séance », qui relit le score du jour qu'« Aujourd'hui » vient d'enregistrer, en même temps que
    /// « Planning », qui tient compte des courses d'Apple Santé qu'« Aujourd'hui » vient de lire ; les compléments et les rappels
    /// à côté, indépendants. Stats et Profil, une fois leur onglet ouvert, en dernier : ils lisent ce que le passage du jour vient
    /// de mettre à jour.
    private func reloadTabs(today: TodayModel) async {
        let train = train
        let planning = planning
        let stats = stats
        let profileModel = profileModel
        let supplements = supplements
        async let supplementsReloaded: Void = reloadSupplements(supplements)
        await today.refresh()
        async let trainReloaded: Void = refresh(train)
        await planning?.load()
        await trainReloaded
        async let statsReloaded: Void = reloadIfOpened(stats)
        if let profileModel, profileModel.hasLoaded { await profileModel.load() }
        await statsReloaded
        await supplementsReloaded
    }

    private func refresh(_ train: TrainModel?) async {
        await train?.refresh()
    }

    /// Un écran a changé des données que d'autres onglets affichent (séance supprimée ou corrigée, import Hevy, check-in) : les
    /// onglets se relisent. Une demande arrivée pendant cette relecture en vaut une seconde, une seule (#207).
    func tabsDataChanged() {
        guard destination == .main else { return }
        tabsReload.request()
    }

    /// La relecture en cours, que les tests attendent.
    var pendingDataChangeReload: Task<Void, Never>? { tabsReload.task }

    private func reloadAfterDataChange() async {
        guard destination == .main, let today else { return }
        // Cette relecture vaut celle d'un retour au premier plan : l'enregistrement qui l'a causée, et le score qu'elle
        // réenregistre, ne font pas tout relire une seconde fois au retour suivant. Si une relecture du retour au premier plan
        // tourne déjà, elle garde la porte : chaque onglet retient la demande et se relit après sa lecture en cours.
        let start = dependencies.now()
        let holdsGate = reloadGate.beginRequestedReload()
        await reloadTabs(today: today)
        if holdsGate { reloadGate.endReload(at: start) }
        dataChangeReloads += 1
    }

    /// Les statistiques relisent tout l'historique : seulement une fois l'onglet ouvert (son `.task` charge la première fois).
    private func reloadIfOpened(_ stats: StatsModel?) async {
        if let stats, stats.hasLoaded { await stats.load() }
    }

    private func reloadSupplements(_ supplements: SupplementsModel?) async {
        await supplements?.load()
        await refreshSupplementReminders()
    }

    /// Les rappels de compléments couvrent 14 jours : chaque lancement et chaque retour au premier plan les recalculent, et
    /// réécrivent dans Apple Santé les prises faites iPhone verrouillé (spec M5 §5, §7). Les rappels du coucher, sur sept soirs,
    /// sont recalculés au même moment. Le rappel de photos de corps, dont les trois échéances sont peut-être passées, repart de
    /// maintenant s'il est actif et que plus rien n'est en attente. Le rappel du dimanche est reposé : une autorisation donnée
    /// entre-temps dans les réglages d'iOS le fait apparaître.
    func refreshSupplementReminders() async {
        guard destination == .main else { return }
        await dependencies.supplementService.retryHealthWrites()
        await dependencies.supplementService.rescheduleReminders()
        await dependencies.bedtimeReminderService.reschedule()
        await dependencies.checkInReminders.reschedule() // Le rappel de check-in suit les mesures de montre relues.
        await dependencies.photos.reminders.resumeIfIdle(now: dependencies.now())
        await dependencies.weekReviewReminders.reschedule()
    }

    /// Relit la séance en cours (les boutons de la Live Activity ont pu la changer) et ferme les Live Activities qui ne
    /// correspondent plus à aucune séance en cours (spec M4 §15.3).
    func refreshLiveSession() async {
        await liveSession?.refresh()
        // Lue au service, pas au coordinateur, en une seule opération : un démarrage en cours n'a pas son activité fermée.
        await dependencies.liveSession.closeStaleActivities()
    }

    /// L'onboarding a enregistré le profil terminé : on passe aux onglets et on relit le profil pour l'ambiance.
    func onboardingFinished() {
        // Le parcours terminé porte le profil retenu : le brouillon devenu profil, dans l'unité de la région (issue #195), ou le
        // profil restauré depuis iCloud, dans la sienne. Son unité devient celle de l'app avant que les onglets lisent leurs
        // textes ; celle d'un brouillon écarté n'est jamais appliquée.
        if let onboarding, onboarding.isFinished { SharedWeightUnit.apply(onboarding.profile.weightUnit) }
        show(.main)
        // L'onboarding vient de demander l'accès à Apple Santé : les observateurs lancés au démarrage, avant, ont échoué.
        dependencies.backgroundDelivery?.restart()
        Task { await reloadProfile() }
    }

    /// Après une suppression totale réussie, plus aucun profil : retour à l'onboarding, sans séance ni course, sans Live Activity
    /// ni notification de repos ou d'oubli (spec M4 §16).
    func dataErased() async {
        await dependencies.liveSession.discardAfterErase()
        // Une course en cours est abandonnée de même : son brouillon vient d'être effacé.
        await dependencies.run.service.discard()
        await resolve()
    }

    private func resolve() async {
        let loaded: Result<UserProfile?, any Error>
        do {
            loaded = .success(try await dependencies.profiles.load())
        } catch {
            loaded = .failure(error)
        }
        profile = try? loaded.get()
        await adoptPoundDefaultsIfNeeded()
        switch LaunchDestination.resolve(storeOpened: dependencies.storeError == nil, profile: loaded) {
        case .main: show(.main)
        case .onboarding: show(.onboarding)
        case .storageUnavailable: show(.storageUnavailable)
        }
    }

    /// Un profil resté en livres depuis l'ancien onboarding, avec le matériel par défaut en kilos (barre de 44,1 lb, disques de
    /// 55,1 lb) : il prend une fois le matériel par défaut en livres (`WeightUnitDefaults`).
    private func adoptPoundDefaultsIfNeeded() async {
        guard var copy = profile, WeightUnitDefaults.adoptPoundDefaultsIfNeeded(&copy) else { return }
        let update = try? await dependencies.profiles.update { stored in
            if WeightUnitDefaults.adoptPoundDefaultsIfNeeded(&stored) { stored.updatedAt = .now }
        }
        if let after = update?.after { profile = after }
    }

    private func reloadProfile() async {
        profile = try? await dependencies.profiles.load()
    }

    private func show(_ next: Destination) {
        switch next {
        case .loading, .storageUnavailable:
            onboarding = nil
            dropMainModels()
        case .onboarding:
            dropMainModels()
            onboarding = OnboardingModel(environment: dependencies.onboardingEnvironment())
        case .main:
            onboarding = nil
            if destination != .main || today == nil {
                // Une séance supprimée ou corrigée, un import Hevy, un check-in : tous les onglets se relisent (#207).
                let changed: DataChangeHandler = { [weak self] in self?.tabsDataChanged() }
                today = TodayModel(environment: dependencies.todayEnvironment(onDataChanged: changed))
                train = TrainModel(environment: dependencies.trainEnvironment(onDataChanged: changed))
                planning = PlanningModel(environment: dependencies.planningEnvironment(onDataChanged: changed))
                stats = StatsModel(environment: dependencies.statsEnvironment(onDataChanged: changed))
                // Un réglage enregistré (ambiance, apparence, prénom) s'applique tout de suite à la racine ; un nouvel objectif de
                // sommeil recalcule tout de suite le score du jour pas encore figé.
                profileModel = ProfileModel(environment: dependencies.profileEnvironment(onDataChanged: changed)) { [weak self] saved in
                    guard let self else { return }
                    let goalChanged = saved.sleepGoalMinutes != profile?.sleepGoalMinutes
                    let unitChanged = profile.map { $0.weightUnit != saved.weightUnit } ?? false
                    profile = saved
                    // Une autre unité de poids : les onglets relisent leurs textes (poids, charges, widgets).
                    if unitChanged, let today {
                        Task { await self.reloadTabs(today: today) }
                        return
                    }
                    guard goalChanged, let today else { return }
                    // Une lecture déjà en cours, peut-être sur l'ancien objectif, en refait une à la fin.
                    Task { await today.refresh() }
                }
                let liveSession = LiveSessionCoordinator(environment: dependencies.liveSessionEnvironment())
                self.liveSession = liveSession
                let run = RunCoordinator(environment: dependencies.runEnvironment { [weak liveSession] in
                    liveSession?.current != nil
                })
                self.run = run
                pastSession = PastSessionCoordinator(environment: dependencies.pastSessionEnvironment())
                supplements = SupplementsModel(environment: dependencies.supplementsEnvironment())
                sessionIntents?.coordinator = liveSession
                sessionIntents?.runCoordinator = run
                // Les onglets neufs se chargent eux-mêmes en s'affichant : un retour au premier plan juste après ne relit pas.
                reloadGate.endReload(at: dependencies.now())
            }
        }
        destination = next
    }

    private func dropMainModels() {
        today = nil
        train = nil
        planning = nil
        stats = nil
        profileModel = nil
        liveSession = nil
        run = nil
        pastSession = nil
        supplements = nil
        sessionIntents?.coordinator = nil
        sessionIntents?.runCoordinator = nil
    }
}
