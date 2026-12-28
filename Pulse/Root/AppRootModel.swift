import Foundation
import LiveSessionFeature
import MixedSessionFeature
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

/// Where the app stands: loading the profile, onboarding, or tabs. Each entry into a destination starts from a new model.
@MainActor
@Observable
final class AppRootModel {
    enum Destination: Equatable {
        case loading
        case onboarding
        case main
        /// The storage could not be opened or read: a screen that says so, in place of onboarding.
        case storageUnavailable
    }

    private(set) var destination: Destination = .loading
    /// The saved profile, read at load and rewritten by the settings; it gives the app its theme, appearance and weight unit.
    private(set) var profile: UserProfile? {
        didSet {
            if let unit = profile?.weightUnit { SharedWeightUnit.apply(unit) }
        }
    }
    private(set) var onboarding: OnboardingModel?
    private(set) var today: TodayModel?
    private(set) var train: TrainModel?
    /// The Planning tab: the dated week, the streak and the month.
    private(set) var planning: PlanningModel?
    /// The Stats tab: the load, biometrics, muscles, attendance and records of the period.
    private(set) var stats: StatsModel?
    /// The Profile tab: the summary, the weight, the settings and the stored data.
    private(set) var profileModel: ProfileModel?
    /// The live session of the tabs: the « Reprendre la séance » banner and the full-screen cover.
    private(set) var liveSession: LiveSessionCoordinator?
    /// The run of the tabs: the full-screen run screen, the « Reprendre la course » banner and the resume and forgotten-run
    /// alerts.
    private(set) var run: RunCoordinator?
    /// The mixed day of the tabs: its full screen, its resume bar and its interrupted-session alert.
    private(set) var mixed: MixedCoordinator?
    /// Entering a past session, next to the live session.
    private(set) var pastSession: PastSessionCoordinator?
    /// Today's supplements, shared by the Today card and the Supplements screen (Today and Profile).
    private(set) var supplements: SupplementsModel?

    let dependencies: AppDependencies
    /// The Live Activity buttons reread the session of the tabs; `nil` in tests.
    private let sessionIntents: SessionIntentWiring?
    /// Decides whether a return to the foreground reloads the tabs: day changed, data changed, or last reload too old.
    @ObservationIgnored private var reloadGate = ActivationReloadGate()
    /// The tab reloads done by a return to the foreground, for tests.
    @ObservationIgnored private(set) var activationReloads = 0
    /// Notifies the gate of a SwiftData save, an iCloud import or a time zone change.
    @ObservationIgnored private var changeObserver: DataChangeObserver?
    /// The appearance kept at the last launch, shown while the profile is being read.
    @ObservationIgnored private let launchAppearance: Appearance
    /// The tab reload requested by a screen that changed data; one at a time (#207).
    @ObservationIgnored private lazy var tabsReload = CoalescedReload { [weak self] in await self?.reloadAfterDataChange() }
    /// The tab reloads done after a data change in a screen, for tests.
    @ObservationIgnored private(set) var dataChangeReloads = 0
    /// The last full records recompute started as a background task, for tests.
    @ObservationIgnored private(set) var recordsRepairTask: Task<Bool, Never>?

    /// `changes`: the notification center observed; a separate one in tests, which the saves of other tests do not touch.
    /// `launchAppearance`: the appearance to show before the profile is read.
    init(dependencies: AppDependencies, sessionIntents: SessionIntentWiring? = nil, changes: NotificationCenter = .default,
         launchAppearance: Appearance = .light) {
        self.dependencies = dependencies
        self.sessionIntents = sessionIntents
        self.launchAppearance = launchAppearance
        // The persistent history says what each iCloud import touched: only session imports redo the records (#275).
        let imports = dependencies.cloudImports
        changeObserver = DataChangeObserver(
            center: changes, importedEntities: { try await imports.importedEntityNames() },
            onChange: { [weak self] kind in Task { @MainActor in self?.noteDataChange(kind) } })
    }

    /// Data changed outside the screens (day change in the background, notification action, other device, time zone): the
    /// next return to the foreground reloads the tabs. An iCloud import or a time zone change that arrives during a reload
    /// still counts; a save that arrives during a reload is its own.
    func noteDataChange(_ kind: DataChangeObserver.Kind = .external(affectsRecords: true)) {
        switch kind {
        case .save: reloadGate.noteSave()
        case let .external(affectsRecords):
            reloadGate.noteExternalChange()
            // An iCloud import brought sessions, sets or records: the records are fully redone on the next run (#214). An import
            // without sessions and a time zone change do not touch them (#275).
            guard affectsRecords else { return }
            let repair = dependencies.recordsRepair
            Task { await repair.noteExternalChange() }
        }
    }

    var theme: Theme {
        profile?.theme ?? .amber
    }

    /// The profile appearance. While it is being read, the one kept at the last launch: a dark profile does not open on a
    /// light flash (#208). Light without a profile once the read is done (onboarding, storage unavailable).
    var appearance: Appearance {
        if let profile { return profile.appearance }
        return destination == .loading ? launchAppearance : .light
    }

    /// The figure of the muscle maps: the one for the profile sex, female without a profile or for « Autre ».
    var muscleMapFigure: MuscleMapFigure {
        MuscleMapFigure(sex: profile?.sex ?? .unspecified)
    }

    func load() async {
        #if DEBUG
        await dependencies.applyLaunchSeed()
        #endif
        await start()
    }

    /// True when the store is open but the read failed: reading again may be enough. False when the app runs on the
    /// in-memory fallback store, which only a relaunch of the app replaces.
    var canRetryStorage: Bool {
        dependencies.storeError == nil
    }

    /// « Réessayer » of the storage unavailable screen.
    func retryStorage() async {
        await start()
    }

    private func start() async {
        await resolve()
        // Without storage, no session in progress can be read: closing the « orphelines » Live Activities would cut a real session.
        guard destination != .storageUnavailable else { return }
        await refreshActivities()
        await refreshSupplementReminders()
        await noteImportsSinceLastLaunch()
        repairRecords()
    }

    /// An iCloud import done while the app was closed or in the background, before the root observed, told no one: reading
    /// the history from the kept token finds it, and the records recompute that follows accounts for it (#275).
    private func noteImportsSinceLastLaunch() async {
        guard destination == .main, let kind = await changeObserver?.importsSinceLastRead(),
              kind == .external(affectsRecords: true) else { return }
        await dependencies.recordsRepair.noteExternalChange()
    }

    /// The full records recompute, once per app version or after an iCloud import (#214), as a background task: it holds
    /// back neither the launch nor the screen. Without a finished profile, there is no history to redo.
    private func repairRecords() {
        guard destination == .main else { return }
        let repair = dependencies.recordsRepair
        recordsRepairTask = Task.detached(priority: .utility) { await repair.runIfNeeded() }
    }

    /// On return to the foreground: always the session in progress, the run and the mixed day (the Live Activity buttons may
    /// have changed them). The tabs are reloaded only if the day changed, if data changed outside the screens, or if the last
    /// reload is over ten minutes old: two close returns (notification center, widget) reload only once.
    func becameActive(at date: Date? = nil) async {
        // Apple Health access may have been granted in Settings while the app was in the background.
        dependencies.backgroundDelivery?.restartIfStopped()
        guard destination == .main, let today else { return }
        repairRecords()
        await refreshActivities()
        let start = date ?? dependencies.now()
        guard reloadGate.beginReload(at: start, calendar: dependencies.calendar) else { return }
        await reloadTabs(today: today)
        reloadGate.endReload(at: start)
        activationReloads += 1
    }

    /// « Aujourd'hui », then « Séance », which rereads the score of the day that « Aujourd'hui » just saved, at the same
    /// time as « Planning », which accounts for the Apple Health runs that « Aujourd'hui » just read; the supplements and
    /// reminders alongside, independent. Stats and Profile, once their tab is open, last: they read what the day's run
    /// just updated.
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

    /// A screen changed data that other tabs show (session deleted or corrected, Hevy import, check-in): the tabs reload.
    /// A request that arrives during this reload is worth a second one, only one (#207).
    func tabsDataChanged() {
        guard destination == .main else { return }
        tabsReload.request()
    }

    /// The reload in progress, which the tests wait for.
    var pendingDataChangeReload: Task<Void, Never>? { tabsReload.task }

    private func reloadAfterDataChange() async {
        guard destination == .main, let today else { return }
        // This reload counts as one from a return to the foreground: the save that caused it, and the score it saves again,
        // do not make everything reload a second time on the next return. If a foreground reload is already running, it keeps
        // the gate: each tab holds the request and reloads after its current read.
        let start = dependencies.now()
        let holdsGate = reloadGate.beginRequestedReload()
        await reloadTabs(today: today)
        if holdsGate { reloadGate.endReload(at: start) }
        dataChangeReloads += 1
    }

    /// The stats reread the whole history: only once the tab is open (its `.task` loads the first time).
    private func reloadIfOpened(_ stats: StatsModel?) async {
        if let stats, stats.hasLoaded { await stats.load() }
    }

    private func reloadSupplements(_ supplements: SupplementsModel?) async {
        await supplements?.load()
        await refreshSupplementReminders()
    }

    /// Supplement reminders cover 14 days: each launch and each return to the foreground recompute them, and write the
    /// intakes taken with the iPhone locked back to Apple Health (spec M5 §5, §7). The bedtime reminders, over seven
    /// evenings, are recomputed at the same time. The body photos reminder, whose three deadlines may have passed, restarts
    /// from now if it is active and nothing is pending anymore. The Sunday reminder is set again: a permission granted
    /// in the meantime in the iOS settings makes it appear.
    func refreshSupplementReminders() async {
        guard destination == .main else { return }
        await dependencies.supplementService.retryHealthWrites()
        await dependencies.supplementService.rescheduleReminders()
        await dependencies.bedtimeReminderService.reschedule()
        await dependencies.checkInReminders.reschedule() // Le rappel de check-in suit les mesures de montre relues.
        await dependencies.photos.reminders.resumeIfIdle(now: dependencies.now())
        await dependencies.weekReviewReminders.reschedule()
    }

    /// Rereads the session in progress (the Live Activity buttons may have changed it) and closes the Live Activities that
    /// match no session in progress anymore (spec M4 §15.3).
    func refreshLiveSession() async {
        await liveSession?.refresh()
        // Read at the service, not the coordinator, in a single operation: a start in progress does not have its activity closed.
        await dependencies.liveSession.closeStaleActivities()
    }

    /// Onboarding saved the finished profile: switch to the tabs and reread the profile for the theme.
    func onboardingFinished() {
        // The finished flow carries the chosen profile: the draft turned into a profile, in the region's unit (issue #195),
        // or the profile restored from iCloud, in its own. Its unit becomes the app's before the tabs read their texts; the
        // unit of a discarded draft is never applied.
        if let onboarding, onboarding.isFinished { SharedWeightUnit.apply(onboarding.profile.weightUnit) }
        show(.main)
        // Onboarding just asked for Apple Health access: the observers started at launch, before, failed.
        dependencies.backgroundDelivery?.restart()
        Task { await reloadProfile() }
    }

    /// After a successful full erase, no profile anymore: back to onboarding, with no session, run or mixed day, no Live Activity
    /// and no rest or forgotten-run notification (spec M4 §16).
    func dataErased() async {
        await discardActivitiesAfterErase()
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

    /// A profile left in pounds since the old onboarding, with the default equipment in kilos (44.1 lb bar, 55.1 lb
    /// plates): it takes the default equipment in pounds once (`WeightUnitDefaults`).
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
                // A session deleted or corrected, a Hevy import, a check-in: all the tabs reload (#207).
                let changed: DataChangeHandler = { [weak self] in self?.tabsDataChanged() }
                today = TodayModel(environment: dependencies.todayEnvironment(onDataChanged: changed))
                train = TrainModel(environment: dependencies.trainEnvironment(onDataChanged: changed))
                planning = PlanningModel(environment: dependencies.planningEnvironment(onDataChanged: changed))
                stats = StatsModel(environment: dependencies.statsEnvironment(onDataChanged: changed))
                // A saved setting (theme, appearance, first name) applies at once at the root; a new sleep goal immediately
                // recomputes the score of the day that is not frozen yet.
                profileModel = ProfileModel(environment: dependencies.profileEnvironment(onDataChanged: changed)) { [weak self] saved in
                    guard let self else { return }
                    let goalChanged = saved.sleepGoalMinutes != profile?.sleepGoalMinutes
                    let unitChanged = profile.map { $0.weightUnit != saved.weightUnit } ?? false
                    profile = saved
                    // Another weight unit: the tabs reload their texts (weight, loads, widgets).
                    if unitChanged, let today {
                        Task { await self.reloadTabs(today: today) }
                        return
                    }
                    guard goalChanged, let today else { return }
                    // A read already in progress, maybe on the old goal, does another one at the end.
                    Task { await today.refresh() }
                }
                let liveSession = LiveSessionCoordinator(environment: dependencies.liveSessionEnvironment())
                self.liveSession = liveSession
                let run = RunCoordinator(environment: dependencies.runEnvironment { [weak liveSession] in
                    liveSession?.current != nil
                })
                self.run = run
                mixed = makeMixedCoordinator(liveSession: liveSession, run: run)
                pastSession = PastSessionCoordinator(environment: dependencies.pastSessionEnvironment())
                supplements = SupplementsModel(environment: dependencies.supplementsEnvironment())
                sessionIntents?.coordinator = liveSession
                sessionIntents?.runCoordinator = run
                // The new tabs load themselves when they appear: a return to the foreground just after does not reload.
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
        mixed = nil
        pastSession = nil
        supplements = nil
        sessionIntents?.coordinator = nil
        sessionIntents?.runCoordinator = nil
    }
}

extension AppRootModel {
    /// True when a newer build wrote the store: the screen says to reinstall it, not to free space.
    var storageIsFromNewerBuild: Bool {
        dependencies.storeIsFromNewerBuild
    }
}
