import NightFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The Stats tab (spec M7 §5 and §12, `stats` mockup): the header, the segment of the six views, the period chips, then the
/// chosen view. The period is kept across launches; touching a strength record pushes the exercise detail screen.
public struct StatsScreen: View {
    private let model: StatsModel
    /// The chosen period, kept as its raw value; pushed into the model on appear and on every choice.
    @AppStorage("stats.period") private var storedPeriod = StatsPeriod.month.rawValue
    @State private var openedExercise: ExerciseReference?
    /// True when the Night screen is pushed from the Sleep card of the Biometrics view.
    @State private var showsNights = false
    /// The model of the Night screen, created when the link is touched: it keeps the displayed night while the screen stays pushed.
    @State private var nightModel: NightModel?
    /// True when the fitness age detail is pushed from its card in the Biometrics view.
    @State private var showsFitnessAge = false
    /// The list of week reviews, created when its row is touched: it keeps its reviews while it stays pushed.
    @State private var weekReviewList: WeekReviewListModel?
    /// The year review, opened full screen from the « Ton année » card.
    @State private var yearReview: YearReviewModel?
    /// At most one tip per opening: the one for the chosen view, if it has not been seen yet (issue #100). The tab stays in
    /// memory: the place reopens each time it becomes visible again, for example after « Revoir les astuces ».
    @State private var tipPlace = PulseTipPlace(.firstAvailable) {
        ChartSelectionTip()
        RecordsTip()
    }

    public init(model: StatsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            content
                .pulseScreenBackground(aura: 0.5)
                .hidingNavigationBar()
                .navigationDestination(item: $openedExercise) { reference in
                    ExerciseSheetView(model: progressionSheet(for: reference))
                }
                .navigationDestination(isPresented: $showsNights) {
                    if let nightModel { NightScreen(model: nightModel) }
                }
                .navigationDestination(isPresented: $showsFitnessAge) {
                    FitnessAgeDetailScreen(model: model)
                }
                .navigationDestination(isPresented: showsWeekReviews) {
                    if let weekReviewList { WeekReviewListScreen(model: weekReviewList) }
                }
        }
        .yearReviewCover(model: $yearReview)
        .onAppear {
            applyStoredPeriod()
            tipPlace.reset()
            updateTipEligibility()
        }
        .onChange(of: storedPeriod) { applyStoredPeriod() }
        // The tip parameters keep their value for the whole launch: once the tab is left, none stays eligible.
        .onDisappear {
            ChartSelectionTip.isEligible = false
            RecordsTip.isEligible = false
        }
        // A record is opened: the gesture is known, so the records tip no longer shows.
        .onChange(of: openedExercise) { _, opened in
            if opened != nil { StatsTips.performed(.openRecord) }
        }
        .task {
            if !model.hasLoaded { await model.load() }
        }
    }

    /// The exercise detail screen, opened on the Progression tab (spec M7 §10).
    private func progressionSheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        let sheet = ExerciseSheetModel(environment: model.environment.train, reference: reference)
        sheet.tab = .progression
        return sheet
    }

    /// Pushes the Night screen on the most recent night.
    private func openNights() {
        nightModel = NightModel(service: model.environment.nights, initialDay: nil, calendar: model.environment.calendar)
        showsNights = true
    }

    /// The list of reviews is pushed as long as its model exists; going back forgets it.
    private var showsWeekReviews: Binding<Bool> {
        Binding(get: { weekReviewList != nil }, set: { if !$0 { weekReviewList = nil } })
    }

    private var fitnessAgeCard: FitnessAgeCard {
        FitnessAgeCard(reading: model.fitnessAge, failed: model.fitnessAgeFailed, isAuthorizing: model.isAuthorizingFitnessAge,
                       calendar: model.environment.calendar, today: model.environment.now(),
                       onAuthorize: { Task { await model.authorizeFitnessAge() } }, onOpen: { showsFitnessAge = true },
                       onRetry: { Task { await model.retryFitnessAge() } })
    }

    private func applyStoredPeriod() {
        model.period = StatsPeriod(rawValue: storedPeriod) ?? .month
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                header
                if let summary = model.yearSummary {
                    YearReviewCard(summary: summary, calendar: model.environment.calendar) {
                        yearReview = model.yearReviewModel()
                    }
                }
                StatsViewSegment(model: model)
                ChoicePills(options: StatsPeriod.allCases.map { (value: $0, label: $0.title) }, selection: periodSelection,
                            groupLabel: String(localized: "Période", bundle: .module))
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let snapshot = model.snapshot {
                    PulseTipView(place: tipPlace)
                    section(snapshot)
                    if model.environment.weekReviews != nil {
                        WeekReviewsRow { weekReviewList = model.weekReviewListModel() }
                    }
                } else if !model.hasLoaded {
                    ProgressView()
                        .accessibilityLabel(String(localized: "Chargement des statistiques", bundle: .module))
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.load() }
        .onChange(of: tipEligibility) { updateTipEligibility() }
        // On the container, always present: the error is announced on every failure, even with identical text.
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
    }

    private func updateTipEligibility() {
        ChartSelectionTip.isEligible = tipEligibility.chart
        RecordsTip.isEligible = tipEligibility.records
    }

    /// The tips that the displayed view makes eligible: a finger on a chart, or records to touch.
    private var tipEligibility: StatsTipEligibility {
        guard let snapshot = model.snapshot else { return StatsTipEligibility(chart: false, records: false) }
        return StatsTipEligibility(
            chart: StatsTipRules.chartSelection(view: model.view, longestSeries: StatsTipRules.longestSeries(snapshot, view: model.view)),
            records: StatsTipRules.records(view: model.view, rows: StatsTipRules.recordRows(snapshot.records)))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(intervalTitle)
                .pulseEyebrow(PulsePalette.text2)
            Text(String(localized: "Statistiques", bundle: .module))
                .font(PulseFont.title(.largeTitle, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(StatsIdentifiers.screen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// « Du 22 oct. au 20 nov. »: the sliding window of the chosen period.
    private var intervalTitle: String {
        let calendar = model.environment.calendar
        let interval = model.period.interval(now: model.environment.now(), calendar: calendar)
        let last = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
        let start = StatsText.dayMonth(interval.start, calendar: calendar, month: .abbreviated)
        let end = StatsText.dayMonth(last, calendar: calendar, month: .abbreviated)
        return String(localized: "Du \(start) au \(end)", bundle: .module)
    }

    private var periodSelection: Binding<StatsPeriod?> {
        Binding(get: { StatsPeriod(rawValue: storedPeriod) ?? .month },
                set: { if let period = $0 { storedPeriod = period.rawValue } })
    }

    /// The chosen view, on the period of the displayed reading (not the requested one, still being read).
    @ViewBuilder
    private func section(_ snapshot: StatsSnapshot) -> some View {
        let window = StatsWindow(period: snapshot.period, now: model.environment.now(), calendar: model.environment.calendar)
        switch model.view {
        case .load:
            LoadSection(load: snapshot.load, window: window)
        case .biometry:
            BiometrySection(biometry: snapshot.biometry, window: window, onOpenNights: openNights, fitnessAge: fitnessAgeCard)
        case .muscles:
            MusclesSection(muscles: snapshot.muscles, window: window)
        case .attendance:
            AttendanceSection(attendance: snapshot.attendance, window: window)
        case .sessions:
            SessionsSection(sessions: snapshot.sessions, window: window)
        case .records:
            RecordsSection(records: snapshot.records, window: window) { openedExercise = $0 }
        }
    }
}

/// The segment of the six views. It scrolls horizontally: in French the six titles do not fit on an iPhone, even at the
/// default text size. While views remain to the right, the trailing edge fades so the cut is visible, and the selected view
/// scrolls into sight.
private struct StatsViewSegment: View {
    let model: StatsModel
    @State private var hasMoreTrailing = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(StatsView.allCases) { view in
                        button(view).id(view)
                    }
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.x + geometry.containerSize.width < geometry.contentSize.width - 1
            } action: { _, more in
                hasMoreTrailing = more
            }
            .mask {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, hasMoreTrailing ? .clear : .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 32)
                }
            }
            .onChange(of: model.view) { _, view in
                withAnimation(.snappy) { proxy.scrollTo(view, anchor: .center) }
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(PulsePalette.line).frame(height: 1)
        }
    }

    private func button(_ view: StatsView) -> some View {
        let isSelected = model.view == view
        return Button {
            guard !isSelected else { return }
            model.view = view
            PulseHaptics.selection()
        } label: {
            Text(view.title)
                .font(.subheadline.weight(isSelected ? .bold : .semibold))
                .foregroundStyle(isSelected ? PulsePalette.text : PulsePalette.text2)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Rectangle().fill(PulsePalette.ink).frame(height: 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
