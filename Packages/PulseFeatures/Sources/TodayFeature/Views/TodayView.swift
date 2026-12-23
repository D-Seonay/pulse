import CheckInFeature
import NightFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SupplementsFeature
import SwiftUI

/// The « Aujourd'hui » tab: header, recovery card (or check-in), today's session, training load and trends,
/// with its mobility sheet and the « Pourquoi » screen, pushed onto its navigation stack. The day's main action
/// (`TodayPrimaryAction`: « Démarrer », mobility, the run or the resume) is docked at the bottom of the screen: it stays under
/// the thumb, whatever the scroll position. « Démarrer » hands the session to start back to the app, which opens the live
/// screen; « Reprendre la séance » asks it to reopen the one in progress; « Démarrer la course » hands back the run to start.
/// The Supplements card, under the session, opens the Supplements screen in the same stack.
public struct TodayView: View {
    private let model: TodayModel
    private let supplements: SupplementsModel?
    private let onOpenProfile: () -> Void
    private let onStartSession: (SessionLaunch) -> Void
    private let onResumeSession: () -> Void
    private let onStartRun: (RunLaunch) -> Void
    /// Without a program, « Créer une routine »: the app opens the Session tab.
    private let onCreateRoutine: () -> Void
    /// A session caught up from the card changes the plan: the app reschedules the reminders that depend on it.
    private let onPlanChanged: () -> Void
    /// « Voir le bilan » of the Sunday evening and Monday entry: the app opens that week's recap (its Monday). Without it,
    /// the entry does not appear.
    private let onOpenWeekReview: ((Date) -> Void)?
    /// The pushed Supplements screen; the app holds it so a tapped reminder opens it. Without it, the Today tab keeps its own.
    private let showsSupplements: Binding<Bool>?
    @State private var localShowsSupplements = false
    /// The Night screen model, created when the Sleep tile is touched: it keeps the displayed night while the screen stays pushed.
    @State private var nightModel: NightModel?
    /// The log, created when the « Hier soir » card link is touched: it keeps its pages while it stays pushed.
    @State private var carnetModel: CarnetModel?

    public init(model: TodayModel, supplements: SupplementsModel? = nil, showsSupplements: Binding<Bool>? = nil,
                onOpenProfile: @escaping () -> Void, onStartSession: @escaping (SessionLaunch) -> Void,
                onResumeSession: @escaping () -> Void, onStartRun: @escaping (RunLaunch) -> Void = { _ in },
                onCreateRoutine: @escaping () -> Void = {}, onPlanChanged: @escaping () -> Void = {},
                onOpenWeekReview: ((Date) -> Void)? = nil) {
        self.model = model
        self.supplements = supplements
        self.showsSupplements = showsSupplements
        self.onOpenProfile = onOpenProfile
        self.onStartSession = onStartSession
        self.onResumeSession = onResumeSession
        self.onStartRun = onStartRun
        self.onCreateRoutine = onCreateRoutine
        self.onPlanChanged = onPlanChanged
        self.onOpenWeekReview = onOpenWeekReview
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .pulseScreenBackground()
                .pulseDockedAction(isPresented: model.primaryAction != nil) {
                    if let action = model.primaryAction {
                        TodayPrimaryButton(action: action, perform: perform)
                    }
                }
                .pulseAnimation(.snappy, value: model.primaryAction)
                .hidingNavigationBar()
                .navigationDestination(isPresented: $model.isShowingWhy) {
                    WhyView(model: model, onStart: startSessionFromWhy, onResume: resumeSessionFromWhy)
                }
                .navigationDestination(isPresented: isShowingSupplements) {
                    if let supplements { SupplementsView(model: supplements) }
                }
                .navigationDestination(isPresented: $model.isShowingNight) {
                    if let nightModel {
                        NightScreen(model: nightModel)
                            // The day's run just reread Apple Health: the night that arrived in the meantime is shown (#208).
                            .onChange(of: model.lastSync) { Task { await nightModel.load() } }
                    }
                }
                .navigationDestination(isPresented: $model.isShowingCarnet) {
                    if let carnetModel { CarnetView(model: carnetModel) }
                }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .mobility: MobilitySheet()
            case .painReport:
                if let form = model.pain.form {
                    NavigationStack {
                        PainEpisodeSheet(form: form, calendar: model.environment.calendar, now: model.environment.now(),
                                         onCancel: model.closePainReport,
                                         onSave: { Task { await model.savePainReport() } })
                    }
                }
            }
        }
        // The score that arrives or changes under the focus (Health read, check-in submitted) is spoken aloud.
        .onChange(of: model.score) { old, new in
            if let announcement = TodayModel.scoreAnnouncement(old: old, new: new) {
                PulseAnnouncement.post(announcement)
            }
        }
        // A tapped bedtime reminder opens the Night screen; without a night in the cache, the Today tab stays shown.
        .onChange(of: model.nightRequests) {
            if model.canOpenNight { openNight() }
        }
        // The return to the foreground is refreshed by the app root, whatever tab is shown.
        .task {
            await model.refresh()
            await supplements?.load()
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: PulseMetrics.spacing) {
                TodayHeader(model: model, onOpenProfile: onOpenProfile)
                recoveryOrCheckIn
                if let episode = model.painFollowUp {
                    PainFollowUpCard(episode: episode, advisesConsulting: model.advisesConsulting(episode),
                                     errorMessage: model.pain.followUpError, isAnswering: model.pain.isAnswering,
                                     onAnswer: { answer in Task { await model.answerPainFollowUp(answer) } })
                }
                SessionCard(model: model, onWhy: model.openWhy, onResume: onResumeSession, onStartRun: onStartRun,
                            onCreateRoutine: onCreateRoutine, onStartWithoutCheckIn: startSession,
                            onPlanChanged: onPlanChanged)
                if model.offersPainReport {
                    PainCard(model: model)
                }
                if let review = model.blockReview {
                    BlockEndCard(review: review, errorMessage: model.blockEnd.error, isRelaunching: model.blockEnd.isRelaunching,
                                 onRelaunch: { Task { await model.relaunchBlock() } }, onLater: model.postponeBlockReview)
                }
                if let offer = model.deloadOffer {
                    DeloadOfferCard(offer: offer, errorMessage: model.deloadErrorMessage) { accepted in
                        Task { await model.decideDeload(accepted) }
                    }
                }
                if let onOpenWeekReview {
                    WeekReviewEntry(now: model.environment.now(), calendar: model.environment.calendar, onOpen: onOpenWeekReview)
                }
                if let supplements {
                    SupplementsCard(model: supplements) { isShowingSupplements.wrappedValue = true }
                }
                if let journal = model.journal {
                    JournalCard(model: journal, onOpenCarnet: openCarnet)
                }
                PulseSectionHeader(String(localized: "Tendances", bundle: .module))
                LoadCard(content: model.load)
                TrendTilesView(tiles: model.trends, onOpenSleep: openNightAction)
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable {
            await model.refresh()
            await supplements?.load()
        }
    }

    /// The Sleep tile action, only when it shows a night. A typed property rather than a ternary on a
    /// method reference: the Release compiler fails on the latter (see PlanningView, 969406b).
    private var openNightAction: (() -> Void)? {
        guard model.canOpenNight else { return nil }
        return { openNight() }
    }

    /// Pushes the Night screen on the night that ended this morning (or the most recent).
    private func openNight() {
        let environment = model.environment
        nightModel = NightModel(service: environment.nights, initialDay: environment.now(), calendar: environment.calendar)
        model.isShowingNight = true
    }

    /// Pushes the log, on a fresh read.
    private func openCarnet() {
        carnetModel = model.makeCarnet()
        model.isShowingCarnet = carnetModel != nil
    }

    private var isShowingSupplements: Binding<Bool> {
        showsSupplements ?? $localShowsSupplements
    }

    /// The docked button: « Démarrer » starts the card's session, mobility opens its sheet, the run starts, the session in
    /// progress reopens.
    private func perform(_ action: TodayPrimaryAction) {
        switch action {
        case .startSession: startSession()
        case .startMobility: model.startMobility()
        case .startRun(let launch): onStartRun(launch)
        case .resumeSession: onResumeSession()
        }
    }

    private func startSession() {
        if let launch = model.shownSessionLaunch() {
            onStartSession(launch)
        }
    }

    /// From the « Pourquoi » screen: the session opens full screen and the screen closes behind it, the Today tab returns
    /// at the end of the session.
    private func startSessionFromWhy() {
        model.closeWhy()
        startSession()
    }

    private func resumeSessionFromWhy() {
        model.closeWhy()
        onResumeSession()
    }

    /// Apple Health access was never requested (step skipped in onboarding): the check-in banner offers to
    /// connect it; `nil` otherwise, the banner talks about the missing night data.
    private var healthOffer: CheckInHealthOffer? {
        guard !model.healthAccessRequested else { return nil }
        return CheckInHealthOffer(connect: { Task { await model.connectHealth() } }, isConnecting: model.isConnectingHealth,
                                  errorMessage: model.healthAccessError)
    }

    /// The data is not enough: the check-in takes the place of the recovery card, the session stays below. It carries
    /// its section title, like Trends: with or without the Health banner, the Today tab says what it asks. The
    /// saving error is shown right above the check-in button.
    @ViewBuilder
    private var recoveryOrCheckIn: some View {
        if case .needsCheckIn(let missing) = model.score {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                PulseSectionHeader(String(localized: "Check-in du matin", bundle: .module))
                CheckInView(form: model.checkIn, scrollable: false, errorMessage: model.errorMessage,
                            isSubmitting: model.isSubmittingCheckIn, healthOffer: healthOffer, missing: missing) { _ in
                    Task { await model.submitCheckIn() }
                }
            }
            // The message appears under the focus, on a container that stays there: the announcement follows its change.
            .pulseAnnounceError(model.errorMessage)
            .pulseAnnounceError(model.healthAccessError)
        } else {
            RecoveryCard(score: model.score, factors: model.factors, marker: model.marker, spokenMarker: model.spokenMarker,
                         onWhy: model.openWhy, isLoading: model.isLoading, scoreFailed: model.scoreFailed)
        }
    }
}

/// The day's main action, docked at the bottom of the screen: its label, its icon, and the identifier it had in the card.
private struct TodayPrimaryButton: View {
    let action: TodayPrimaryAction
    let perform: (TodayPrimaryAction) -> Void

    var body: some View {
        Button {
            perform(action)
        } label: {
            Label(action.title, systemImage: action.systemImage)
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier(action.identifier)
    }
}

/// « Bonjour Mathéo », the date, the « Synchro 08:00 » pill that restarts the read and the profile button.
private struct TodayHeader: View {
    let model: TodayModel
    let onOpenProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: PulseSpacing.sm) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.dateText)
                        .pulseEyebrow(PulsePalette.text2)
                    Text(model.greeting)
                        .font(PulseFont.title(.largeTitle, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: PulseSpacing.sm)
                profileButton
            }
            syncPill
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileButton: some View {
        Button(action: onOpenProfile) {
            IconChip(systemName: "person", size: PulseMetrics.minTapTarget)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(String(localized: "Profil", bundle: .module))
    }

    private var syncPill: some View {
        Button {
            Task { await model.refresh() }
        } label: {
            HStack(spacing: PulseSpacing.sm) {
                // During the read, an indicator in place of the dot: the touch was taken into account.
                if model.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 12, height: 12)
                } else {
                    Circle()
                        .fill(model.lastSyncText == nil ? PulsePalette.muted : PulsePalette.text)
                        .frame(width: 6, height: 6)
                }
                Text(syncText)
                    .pulseEyebrow(PulsePalette.text2)
            }
            .padding(.horizontal, PulseSpacing.md)
            .frame(minHeight: 32)
            .background(PulsePalette.surface.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(PulsePalette.strokeStrong, lineWidth: 1))
            // The pill stays at 32 points; the touch target goes up to 44.
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(model.isLoading)
        .accessibilityLabel(model.syncAccessibilityText)
        .accessibilityValue(model.isLoading ? String(localized: "Lecture en cours", bundle: .module) : "")
        .accessibilityHint(String(localized: "Relit tes données Apple Santé", bundle: .module))
    }

    private var syncText: String {
        guard let time = model.lastSyncText else { return String(localized: "Pas encore synchronisé", bundle: .module) }
        return String(localized: "Synchro \(time)", bundle: .module)
    }
}

private extension View {
    /// The Today tab has its own header: the navigation bar only appears on the pushed screen. No effect on Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
