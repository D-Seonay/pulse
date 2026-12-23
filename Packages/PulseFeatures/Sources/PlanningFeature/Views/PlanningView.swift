import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The Planning tab (spec M6 §7, mockup `planning`): the 7-day strip, the day card and its start button, the week as a card of
/// seven rows with their moves, then the month and the streak. A completed session opens with a tap.
public struct PlanningView: View {
    private let model: PlanningModel
    private let train: TrainModel
    private let onStartSession: (SessionLaunch) -> Void
    private let onResumeSession: () -> Void
    private let onStartRun: ((RunLaunch) -> Void)?
    private let onPlanChanged: () -> Void
    @State private var path: [PlanningDestination] = []
    /// The planned day tapped in the month calendar: on returning to the tab, the « Cette semaine » list scrolls to it.
    @State private var pendingDay: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `train` gives the day's session adjusted to the score and its launch, like the Session tab; `onStartSession` starts the
    /// session returned; `onResumeSession` reopens the one in progress. `onStartRun` starts the run returned: without it, the day
    /// card does not offer « Courir ». `onPlanChanged` tells the app that a move changed the week, to reload the other tabs.
    public init(model: PlanningModel, train: TrainModel, onStartSession: @escaping (SessionLaunch) -> Void,
                onResumeSession: @escaping () -> Void, onStartRun: ((RunLaunch) -> Void)? = nil,
                onPlanChanged: @escaping () -> Void = {}) {
        self.model = model
        self.train = train
        self.onStartSession = onStartSession
        self.onResumeSession = onResumeSession
        self.onStartRun = onStartRun
        self.onPlanChanged = onPlanChanged
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                content(proxy: proxy)
            }
            .pulseScreenBackground(aura: 0.5)
            .hidingNavigationBar()
            .navigationDestination(for: PlanningDestination.self, destination: destination)
        }
        .task { await refresh() }
        // Coming back from a detail screen reloads the week: a session may have been corrected.
        .onChange(of: path) { Task { await refresh() } }
        .confirmationDialog(movingTitle, isPresented: isMoving, titleVisibility: .visible) {
            if let day = model.moving {
                ForEach(model.targets(for: day)) { target in
                    Button("\(model.weekdayName(target.date).capitalized) · \(model.title(of: target))") {
                        Task {
                            await model.swap(day, with: target)
                            await planChanged()
                        }
                    }
                }
            }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) { model.moving = nil }
        } message: {
            Text(String(localized: "Les deux jours échangent leur séance.", bundle: .module))
        }
        .catchUpDialog(model: model, onDone: planChanged)
        .sheet(item: $model.breakDraft, onDismiss: { Task { await planChanged() } }, content: { draft in
            NavigationStack {
                TrainingBreakSheet(model: model, draft: draft)
            }
        })
    }

    private func refresh() async {
        await model.load()
        await train.refresh()
    }

    /// After a move, the week is already reloaded: the day's session and its launch, which come from the Session tab, are reloaded
    /// in turn, then the app reloads the other tabs.
    private func planChanged() async {
        await train.refresh()
        onPlanChanged()
    }

    private func content(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                header
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                if model.hasLoaded {
                    loaded(proxy: proxy)
                } else {
                    ProgressView()
                        .accessibilityLabel(String(localized: "Chargement du planning", bundle: .module))
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await refresh() }
        .pulseAnnounceError(model.errorMessage)
        .onChange(of: path) {
            guard path.isEmpty, let date = pendingDay else { return }
            pendingDay = nil
            proxy.scrollTo(date, anchor: .center)
        }
    }

    /// The strip, the day card, the week and the month entry, once the week is read: before that, it would be an empty week.
    @ViewBuilder
    private func loaded(proxy: ScrollViewProxy) -> some View {
        // Seven columns do not fit beyond `xxxLarge`, and the « Cette semaine » list gives the same days in large size.
        WeekStrip(model: model) { day in select(day, proxy: proxy) }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // While a break covers today, its card takes the day's place: there is no session to start.
        if let pause = model.currentBreak, model.isPausedToday {
            TrainingBreakCard(model: model, pause: pause, onResume: endBreak)
        } else if let today = model.today {
            TodayPlanCard(model: model, train: train, day: today, onStart: start, onResume: onResumeSession,
                          onStartRun: startRunAction)
        }
        if let block = model.block {
            BlockCard(block: block)
        }
        week
        if let pause = model.currentBreak, !model.isPausedToday {
            TrainingBreakCard(model: model, pause: pause, onResume: endBreak)
        } else if model.currentBreak == nil {
            TrainingBreakEntry(onOpen: model.newBreak)
        }
        monthEntry
    }

    /// Ends the break (or cancels one to come), then reads the day's session again.
    private func endBreak() {
        Task {
            await model.endBreak()
            await planChanged()
        }
    }

    /// A day of the strip opens its detail screen if it has one; otherwise the « Cette semaine » list scrolls to it.
    private func select(_ day: PlanningDay, proxy: ScrollViewProxy) {
        if let destination = model.destination(for: day) {
            path.append(destination)
        } else {
            PulseMotion.perform(.default, reduceMotion: reduceMotion) { proxy.scrollTo(day.id, anchor: .center) }
        }
    }

    /// The « Courir » button of the day card, only when the app can start a run.
    private var startRunAction: (() -> Void)? {
        guard onStartRun != nil else { return nil }
        return { startRun() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.weekTitle)
                .pulseEyebrow(PulsePalette.text2)
            Text(String(localized: "Planning", bundle: .module))
                .font(PulseFont.title(.largeTitle, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseSectionHeader(String(localized: "Cette semaine", bundle: .module))
            PulseListCard {
                ForEach(model.days) { day in
                    WeekDayRow(model: model, day: day,
                               onOpen: model.destination(for: day).map { destination in { path.append(destination) } },
                               onKeepPlanned: { keepPlanned(day) })
                        .id(day.id)
                }
            }
            if model.overview?.hasUserMoves == true {
                Button(String(localized: "Rétablir la semaine type", bundle: .module)) {
                    Task {
                        await model.restoreWeek()
                        await planChanged()
                    }
                }
                .buttonStyle(PulseDesignSystem.LinkButtonStyle())
                .accessibilityIdentifier(PlanningIdentifiers.restoreWeek)
            }
            Text(String(localized: "Touche longue sur un jour à venir pour le déplacer, sur un jour manqué pour le rattraper.",
                        bundle: .module))
                .font(.caption)
                .foregroundStyle(PulsePalette.muted)
        }
    }

    @ViewBuilder
    private var monthEntry: some View {
        let button = Button { path.append(.month) } label: {
            PulseRow(systemImage: "flame", title: String(localized: "Mois et régularité", bundle: .module), detail: streakText)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier(PlanningIdentifiers.month)
        if let streak = model.streak, let week = streak.currentWeek {
            button.accessibilityLabel(PlanningText.monthEntrySpoken(weeks: streak.streak, count: week.count, target: week.target))
        } else {
            button
        }
    }

    private var streakText: String {
        guard let streak = model.streak, let week = streak.currentWeek else { return "" }
        return PlanningText.streakRow(weeks: streak.streak, count: week.count, target: week.target)
    }

    /// Starts the day's session from the Session tab; with a session already in progress, reopens it.
    private func start() {
        if train.activeSessionTitle != nil {
            onResumeSession()
        } else if let launch = train.launchToday() {
            onStartSession(launch)
        }
    }

    /// Starts the day's run, like « Courir » on the Session tab; with a session already in progress, reopens it.
    private func startRun() {
        if train.activeSessionTitle != nil {
            onResumeSession()
        } else {
            onStartRun?(train.runLaunch())
        }
    }

    /// « Garder le jour prévu »: gives the day back to the template week, then reloads the day's session.
    private func keepPlanned(_ day: PlanningDay) {
        Task {
            await model.keepPlanned(day)
            await planChanged()
        }
    }

    @ViewBuilder
    private func destination(_ destination: PlanningDestination) -> some View {
        switch destination {
        case .session(let id):
            SessionDetailView(model: model.sessionDetailModel(sessionID: id))
        case .activity(let id):
            ActivityDetailView(model: model.activityDetailModel(sessionID: id))
        case .month:
            MonthView(model: model.monthModel(), onSelect: selectInMonth)
        }
    }

    /// A cell of the month: pushes the detail screen of the session done, or goes back to the week on the planned day.
    private func selectInMonth(_ action: MonthDayAction) {
        switch action {
        case .open(let destination):
            path.append(destination)
        case .showInWeek(let date):
            pendingDay = date
            path.removeAll()
        }
    }

    private var movingTitle: String {
        guard let day = model.moving else { return "" }
        return String(localized: "Déplacer « \(model.title(of: day)) »", bundle: .module)
    }

    private var isMoving: Binding<Bool> {
        Binding(get: { model.moving != nil }, set: { if !$0 { model.moving = nil } })
    }
}

extension View {
    /// The tab has its own header: the navigation bar only appears on pushed screens. No effect on Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
