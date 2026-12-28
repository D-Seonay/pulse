import CheckInFeature
import LiveSessionFeature
import PlanningFeature
import ProfileFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import RunFeature
import StatsFeature
import StoreKit
import SupplementsFeature
import SwiftUI
import TodayFeature
import TrainFeature

/// The five tabs of the app. The live session and the run open full screen over them; a session in progress that is
/// not on screen keeps « Reprendre la séance » in the tab bar accessory (iOS 26.1, at the top before), a run its
/// « Reprendre » banner at the top.
struct MainTabView: View {
    enum Item: Hashable {
        case today
        case planning
        case session
        case stats
        case profile
    }

    let dependencies: AppDependencies
    /// The tab shown: a widget link or the morning notification changes it too.
    @Bindable var router: AppRouter
    let today: TodayModel
    let train: TrainModel
    let planning: PlanningModel
    let stats: StatsModel
    let profile: ProfileModel
    @Bindable var liveSession: LiveSessionCoordinator
    /// The run: the start, run and recap screens, the banner and the resume and forgotten-run alerts.
    @Bindable var run: RunCoordinator
    /// Entering a past session, opened from the Session tab.
    @Bindable var pastSession: PastSessionCoordinator
    let supplements: SupplementsModel
    /// Called after a successful full erase from « Mes données » (or the « Données » debug screen).
    let onErased: () async -> Void
    /// True while an interrupted run is being saved or deleted: the alert does not come back meanwhile.
    @State private var isAnsweringRecovery = false
    /// « Abandonner » of the « Reprendre la séance » accessory, waiting for confirmation.
    @State private var confirmsAbandon = false
    /// The rating request, made once the session screen is closed.
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        // The run has its full screen on a separate view: two full screens on the same view get in each other's way.
        ZStack {
            tabsLayer
        }
        .fullScreenCover(isPresented: $run.isPresented, onDismiss: refreshTabs) {
            RunFlowView(model: run.model())
                .alert(forgottenTitle, isPresented: isShowingForgotten) {
                    forgottenActions
                }
                .alert(run.errorMessage ?? "", isPresented: isShowingRunError(presented: true)) {
                    Button(String(localized: "OK")) { run.errorMessage = nil }
                }
        }
        .alert(recoveryTitle, isPresented: isShowingRecovery) {
            recoveryActions
        }
        .alert(run.errorMessage ?? "", isPresented: isShowingRunError(presented: false)) {
            Button(String(localized: "OK")) { run.errorMessage = nil }
        }
        .modifier(AnalyticsScreens(analytics: dependencies.analytics.tracker, tab: router.selectedTab,
                                   isLiveSessionPresented: liveSession.isPresented, isRunPresented: run.isPresented,
                                   isWeekReviewPresented: router.weekReview != nil))
    }

    /// The « Reprendre » banners, the tabs and the full screen of the live session.
    private var tabsLayer: some View {
        VStack(spacing: 0) {
            if !Self.usesResumeAccessory, let session = liveSession.bannerSession, !liveSession.isPresented {
                ResumeSessionBar(session: session, onResume: resume, onAbandon: { Task { await liveSession.abandonFromBanner() } })
                    .padding(.horizontal, PulseMetrics.spacing)
                    .padding(.bottom, 8)
            }
            if let snapshot = run.current, !run.isPresented {
                ResumeRunBar(snapshot: snapshot, onResume: { Task { await run.resume() } })
                    .padding(.horizontal, PulseMetrics.spacing)
                    .padding(.bottom, 8)
            }
            tabs
        }
        .background(PulsePalette.background)
        .fullScreenCover(isPresented: $liveSession.isPresented, onDismiss: liveSessionClosed) {
            FinishFlow(model: liveSession.model(), flow: liveSession.finishFlow())
                .alert(liveSession.notice ?? "", isPresented: isShowingNotice) {
                    Button(String(localized: "OK")) { liveSession.dismissNotice() }
                }
        }
        // A session started, finished or abandoned changes the Today card and the top of the Session tab.
        .onChange(of: liveSession.current?.id) { refreshTabs() }
        // The « Pris » action of a reminder recorded an intake while the app was running.
        .onChange(of: router.supplementsVersion) { Task { await supplements.load() } }
        // A widget or control link to Today closes the pushed « Pourquoi » screen.
        .onChange(of: router.todayRootVersion) { today.closeWhy() }
        // The « Séance du jour » control: handled as soon as the tabs are there, cold launch included.
        .task(id: router.sessionStartRequests) { await startPendingSession() }
        // The « Pourquoi » (from the score) and « Lancer une course » Siri shortcuts, handled the same way.
        .task(id: router.whyRequests) { await openPendingWhy() }
        .task(id: router.runStartRequests) { await startPendingRun() }
        // A tapped bedtime reminder opens the Night screen, handled the same way.
        .task(id: router.nightRequests) { await openPendingNight() }
        // The tapped Sunday reminder, or the Today entry, opens the week recap as a sheet.
        .sheet(item: $router.weekReview) { weekReviewSheet($0) }
        // A program link opens the received program as a sheet, once nothing covers the tabs.
        .sheet(item: shownSharedProgram) { sharedProgramSheet($0) }
        .alert(liveSession.errorMessage ?? "", isPresented: isShowingError) {
            Button(String(localized: "OK")) { liveSession.dismissError() }
        }
        .confirmationDialog(String(localized: "Abandonner la séance ?"), isPresented: $confirmsAbandon, titleVisibility: .visible) {
            Button(String(localized: "Abandonner"), role: .destructive) { Task { await liveSession.abandonFromBanner() } }
            Button(String(localized: "Continuer la séance"), role: .cancel) {}
        } message: {
            Text(String(localized: "Les séries validées sont gardées, les autres ne sont pas enregistrées."))
        }
    }

    /// The tab bar accessory only exists from iOS 26.1 (`isEnabled`): before, the banner stays at the top.
    private static var usesResumeAccessory: Bool {
        if #available(iOS 26.1, *) { true } else { false }
    }

    /// « Reprendre la séance » under the tabs, for a session in progress that is not on screen.
    @ViewBuilder
    private var resumeAccessory: some View {
        if let session = liveSession.bannerSession {
            ResumeSessionAccessory(session: session, onResume: resume, onAbandon: { confirmsAbandon = true })
        }
    }

    private var tabs: some View {
        TabView(selection: $router.selectedTab) {
            Tab(String(localized: "Aujourd'hui"), systemImage: "sun.max", value: Item.today) {
                TodayView(model: today, supplements: supplements, showsSupplements: $router.isShowingSupplements,
                          onOpenProfile: { router.selectedTab = .profile }, onStartSession: start, onResumeSession: resume,
                          onStartRun: startRun, onCreateRoutine: { router.selectedTab = .session },
                          onPlanChanged: catchUpDone, onOpenWeekReview: { router.weekReview = WeekReviewRequest(weekStart: $0) })
                    // « Vérifier l'accès » of the check-in, under TodayView: the Apple Health diagnostics of Settings, as a sheet.
                    .environment(\.checkInHealthCheck, { router.showsHealthDiagnostics = true })
                    .sheet(isPresented: $router.showsHealthDiagnostics) { healthDiagnosticsSheet }
            }
            Tab(String(localized: "Planning"), systemImage: "calendar", value: Item.planning) {
                PlanningView(model: planning, train: train, onStartSession: start, onResumeSession: resume,
                             onStartRun: startRun, onPlanChanged: planChanged)
            }
            Tab(String(localized: "Séance"), systemImage: "dumbbell", value: Item.session) {
                TrainView(model: train, onOpenToday: { router.selectedTab = .today }, onStartSession: start,
                          onResumeSession: resume, onEnterPastSession: enterPastSession, onStartRun: startRun)
            }
            Tab(String(localized: "Stats"), systemImage: "chart.bar", value: Item.stats) {
                StatsScreen(model: stats)
            }
            Tab(String(localized: "Profil"), systemImage: "person.crop.circle", value: Item.profile) {
                ProfileScreen(model: profile, supplements: supplements, screens: profileScreens,
                              opensBodyPhotos: $router.opensBodyPhotos, onOpenStats: { router.selectedTab = .stats },
                              onOpenRecords: openRecords, onErased: onErased)
            }
        }
        // The tab bar collapses when scrolling down: the content and the anchored Today action gain room.
        .tabBarMinimizeBehavior(.onScrollDown)
        // Above the bar, and in the bar when it collapses: the session resumes without scrolling back to the top of the screen.
        .resumeSessionAccessory(isEnabled: liveSession.current != nil && !liveSession.isPresented) { resumeAccessory }
        // On the tabs rather than next to the live session: two full screens on the same view get in each other's way.
        .fullScreenCover(isPresented: $pastSession.isPresented, onDismiss: refreshTabs) {
            FinishFlow(model: pastSession.model(), flow: pastSession.finishFlow())
        }
        .alert(pastSession.errorMessage ?? "", isPresented: isShowingPastError) {
            Button(String(localized: "OK")) { pastSession.dismissError() }
        }
    }

    /// Starts the session, or presents the one already in progress (the coordinator never starts a second session). A run in
    /// progress prevents it: one activity at a time.
    private func start(_ launch: SessionLaunch) {
        guard run.current == nil else {
            run.errorMessage = String(localized: "Une course est en cours.")
            return
        }
        Task { await liveSession.start(launch) }
    }

    /// The « Séance du jour » control: reopens the session in progress, otherwise reloads Today and starts the session of
    /// the day as the card shows it. With no strength session to start (rest, run, session done), Today stays displayed.
    private func startPendingSession() async {
        guard router.pendingSessionStart else { return }
        router.pendingSessionStart = false
        if liveSession.current == nil {
            // A read already in progress (cold launch, return to the foreground) makes `refresh()` come back right away: we
            // wait for it, a few seconds at most.
            await today.refresh()
            var waits = 0
            while today.isLoading, waits < 50 {
                try? await Task.sleep(for: .milliseconds(100))
                waits += 1
            }
        }
        if liveSession.current != nil {
            resume()
        } else if let launch = today.shownSessionLaunch() {
            start(launch)
        }
    }

    /// Opens the run start screen, or the one of the run already in progress.
    private func startRun(_ launch: RunLaunch) {
        run.prepare(launch)
    }

    /// Opens the past session entry returned by the Session tab form.
    private func enterPastSession(_ launch: SessionLaunch) {
        Task { await pastSession.start(launch) }
    }

    /// « Tout voir » of the records wall: the Stats tab, on the Records view.
    private func openRecords() {
        stats.view = .records
        router.selectedTab = .stats
    }

    /// Reopens the session in progress, on the forgotten session alert if it stayed open for more than 3 h.
    private func resume() {
        Task { await liveSession.resume() }
    }

    /// A move in the planning changes the session of the day and the training days: Today, the supplement reminders and
    /// the bedtime ones follow (the planning and the session reload themselves).
    private func planChanged() {
        Task {
            await today.refresh()
            await supplements.load()
            await dependencies.supplementService.rescheduleReminders()
            await dependencies.bedtimeReminderService.reschedule()
        }
    }

    /// A session caught up from Today changes the plan: Today already reloaded, the supplement reminders and the bedtime
    /// ones follow.
    private func catchUpDone() {
        Task {
            await supplements.load()
            await dependencies.supplementService.rescheduleReminders()
            await dependencies.bedtimeReminderService.reschedule()
        }
    }

    /// The session screen closed: the tabs reload, then the rating request from the recap, if it asked for one, a second
    /// later, when nothing animates anymore (StoreKit ignores a request made while a full screen closes). iOS still
    /// decides whether to show the window: never on TestFlight, at most three times a year on the App Store.
    private func liveSessionClosed() {
        refreshTabs()
        guard liveSession.takePendingReview() else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        }
    }

    private func refreshTabs() {
        Task {
            await today.refresh()
            await train.refresh()
            await planning.load()
            // A finished session sets the « après la séance » reminder and may change the training days.
            await supplements.load()
            await dependencies.supplementService.rescheduleReminders()
            await dependencies.bedtimeReminderService.reschedule()
            // The stats reread the whole history: only once the tab is open (its `.task` loads the first time).
            if stats.hasLoaded { await stats.load() }
            // A finished session changes the streak, the session count, the records and the badges of the profile.
            if profile.hasLoaded { await profile.load() }
        }
    }

    // MARK: Run

    /// « Course interrompue : enregistrer 4,2 km jusqu'à 7 h 52 ? » (spec V2a §5.4).
    private var recoveryTitle: String {
        run.recovery.map { RunText.recoveryMessage($0, calendar: dependencies.calendar) } ?? ""
    }

    @ViewBuilder
    private var recoveryActions: some View {
        Button(String(localized: "Enregistrer")) { answerRecovery { await run.saveInterruptedRun() } }
            .keyboardShortcut(.defaultAction)
        Button(String(localized: "Supprimer"), role: .destructive) { answerRecovery { await run.discardInterruptedRun() } }
    }

    private func answerRecovery(_ action: @escaping @MainActor () async -> Void) {
        isAnsweringRecovery = true
        Task {
            await action()
            isAnsweringRecovery = false
        }
    }

    /// « Course toujours en cours ? Pulse peut la terminer à 7 h 52, ton dernier déplacement. »
    private var forgottenTitle: String {
        run.forgottenEnd.map { RunText.forgottenMessage($0, calendar: dependencies.calendar) } ?? ""
    }

    @ViewBuilder
    private var forgottenActions: some View {
        if let end = run.forgottenEnd {
            let time = RunText.clock(end, calendar: dependencies.calendar)
            Button(String(localized: "Terminer à \(time)")) { Task { await run.finishAtForgottenEnd() } }
                .keyboardShortcut(.defaultAction)
            Button(String(localized: "Continuer"), role: .cancel) { run.dismissForgotten() }
        }
    }

    // The resume alert waits for the coordinator's answer, and the forgotten one resolves in its button (« Terminer » reads
    // the proposed time after the dismissal): a dismissal without a button changes nothing. A failed save shows its error
    // first, then the resume alert comes back.
    private var isShowingRecovery: Binding<Bool> {
        Binding(get: { run.recovery != nil && !run.isPresented && !isAnsweringRecovery && run.errorMessage == nil },
                set: { _ in })
    }

    private var isShowingForgotten: Binding<Bool> {
        Binding(get: { run.forgottenEnd != nil }, set: { _ in })
    }

    /// The run error shows on the run screen when it is open, on the tabs otherwise.
    private func isShowingRunError(presented: Bool) -> Binding<Bool> {
        Binding(get: { run.errorMessage != nil && run.isPresented == presented },
                set: { if !$0 { run.errorMessage = nil } })
    }

    private var isShowingNotice: Binding<Bool> {
        Binding(get: { liveSession.notice != nil }, set: { if !$0 { liveSession.dismissNotice() } })
    }

    private var isShowingPastError: Binding<Bool> {
        Binding(get: { pastSession.errorMessage != nil }, set: { if !$0 { pastSession.dismissError() } })
    }

    private var isShowingError: Binding<Bool> {
        Binding(get: { liveSession.errorMessage != nil }, set: { if !$0 { liveSession.dismissError() } })
    }
}

private extension View {
    /// `tabViewBottomAccessory(isEnabled:)` from iOS 26.1; before, nothing (the top banner stays): the variant without
    /// `isEnabled` of iOS 26.0 would leave an empty capsule with no session in progress.
    @ViewBuilder
    func resumeSessionAccessory<Accessory: View>(isEnabled: Bool, @ViewBuilder content: () -> Accessory) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isEnabled, content: content)
        } else {
            self
        }
    }
}
