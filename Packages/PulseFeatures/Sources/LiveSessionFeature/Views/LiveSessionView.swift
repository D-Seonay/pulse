import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The live session screen (spec M4 §14, §15.1): pure black, the header, one card per exercise, then at the bottom the rest
/// banner and the built-in keypad (or the RPE pills). `onFinish` and `onAbandon` open the caller's confirmations.
public struct LiveSessionView: View {
    private let model: LiveSessionModel
    private let onFinish: () -> Void
    private let onAbandon: () -> Void
    private let onMinimize: (() -> Void)?
    private let showsPhotoButton: Bool
    @State private var rpeSet: UUID?
    @State private var isAddingExercise = false
    /// The swipe at the second set, then « Valider » on the Live Activity at a later session (issue #100): at most one tip
    /// per opening of the screen.
    @State private var tipPlace = PulseTipPlace(.ordered) {
        SwipeSetTip()
        LiveActivityTip()
    }
    @Environment(\.pulseTheme) private var theme

    /// `showsPhotoButton` is false when the recap, which has the Photos section, is open on top: only one of the two screens
    /// posts the VoiceOver photo announcements. `onMinimize` adds the chevron that minimizes the screen without finishing the session.
    public init(model: LiveSessionModel, showsPhotoButton: Bool = true, onFinish: @escaping () -> Void,
                onAbandon: @escaping () -> Void, onMinimize: (() -> Void)? = nil) {
        self.model = model
        self.showsPhotoButton = showsPhotoButton
        self.onFinish = onFinish
        self.onAbandon = onAbandon
        self.onMinimize = onMinimize
    }

    public var body: some View {
        VStack(spacing: 0) {
            LiveHeader(session: model.session, onFinish: onFinish, onAbandon: onAbandon, calendar: model.environment.calendar,
                       photos: showsPhotoButton ? model.photos : nil, onMinimize: onMinimize)
            if let message = model.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }
            exerciseList
        }
        .onAppear(perform: updateTipEligibility)
        .onChange(of: LiveSessionTipRules.swipeSet(in: model.session)) { updateTipEligibility() }
        // The tip parameters keep their value for the whole launch: with the screen closed, none stays eligible.
        .onDisappear {
            SwipeSetTip.isEligible = false
            LiveActivityTip.isEligible = false
        }
        .background(PulsePalette.liveBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomPanel }
        .pulseAnimation(.snappy(duration: 0.2), value: model.focus)
        .pulseAnimation(.snappy(duration: 0.2), value: rpeSet)
        .pulseAnnounceError(model.errorMessage)
        // The rest banner is read after the whole list: its start and its end are announced, once each.
        .pulseAnnounceOnce(restAnnouncement?.text, id: restAnnouncement?.event)
        .sheet(isPresented: $isAddingExercise) { library }
        // The full screen rest timer (issue #184), opened by the banner's ring or the automatic setting.
        .restFullScreenCover(isPresented: isShowingRestFullScreen) { RestFullScreen(model: model) }
        .preferredColorScheme(.dark)
    }

    /// A close by the view (`dismiss()`) also removes the request from the model.
    private var isShowingRestFullScreen: Binding<Bool> {
        Binding(get: { model.isRestFullScreen }, set: { if !$0 { model.closeRestFullScreen() } })
    }

    // MARK: List

    private var exerciseList: some View {
        ScrollViewReader { proxy in
            List {
                // The tip scrolls with the list, as the first row: it does not shift the screen under the thumb.
                if tipPlace.tip != nil {
                    Section {
                        PulseTipView(place: tipPlace)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                    }
                }
                let exercises = model.session.exercises
                let upcoming = model.session.upcomingSetID
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    LiveExerciseCard(model: model, exercise: exercise, index: index, isLast: index == exercises.count - 1,
                                     upcomingSetID: upcoming, rpeSet: $rpeSet)
                }
                Section {
                    addExerciseButton
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets())
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .liveSectionSpacing()
            .contentMargins(.horizontal, 12, for: .scrollContent)
            // A set added or deleted, an exercise moved, a tip arriving: the rows slide instead of jumping.
            .pulseAnimation(.snappy(duration: 0.3), value: layoutSignature)
            .pulseAnimation(.snappy(duration: 0.3), value: tipPlace.tipID)
            .onChange(of: model.focus) { _, focus in
                if let focus { proxy.scrollTo(focus.set, anchor: .center) }
            }
            .onChange(of: rpeSet) { _, set in
                if let set { proxy.scrollTo(set, anchor: .center) }
            }
        }
    }

    /// The session tips follow its sets, at each opening of the screen and at each set validated or reopened.
    private func updateTipEligibility() {
        SwipeSetTip.isEligible = LiveSessionTipRules.swipeSet(in: model.session)
        LiveActivityTip.isEligible = LiveSessionTipRules.liveActivity(in: model.session,
                                                                     activitiesEnabled: LiveSessionTipRules.activitiesEnabled)
    }

    /// What changes the shape of the list: the order of the exercises and of their sets.
    private var layoutSignature: [UUID] {
        model.session.exercises.flatMap { [$0.id] + $0.sets.map(\.id) }
    }

    private var addExerciseButton: some View {
        Button {
            isAddingExercise = true
        } label: {
            Text(String(localized: "+ Ajouter un exercice", bundle: .module))
                .font(.headline)
                .foregroundStyle(Color(PulsePalette.accent(for: theme).accent))
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.97))
        .accessibilityLabel(Self.addExerciseSpokenText)
        .accessibilityIdentifier(LiveSessionIdentifiers.addExercise)
    }

    nonisolated static var addExerciseSpokenText: String {
        String(localized: "Ajouter un exercice", bundle: .module)
    }

    private var restAnnouncement: RestBanner.Announcement? {
        RestBanner.announcement(for: model.session.rest, endReached: model.reachedRestEnd, in: model.session)
    }

    private var library: some View {
        NavigationStack {
            LibraryView(model: LibraryModel(environment: model.train, mode: .pick(multiple: true))) { references in
                isAddingExercise = false
                Task { await model.addExercises(references) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { isAddingExercise = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Bottom of the screen

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            if let rest = model.session.rest {
                // Under the keypad or the pills, the banner keeps its one-row layout: stacked at accessibility sizes, it
                // left no room for the set being entered.
                let isEntering = rpeTarget != nil || model.focus != nil
                RestBanner(model: model, rest: rest)
                    .dynamicTypeSize(...(isEntering ? DynamicTypeSize.xxxLarge : DynamicTypeSize.accessibility5))
                    .pulseTransition(.move(edge: .bottom).combined(with: .opacity))
            }
            // The keypad and the pills stay usable: their text stops at `accessibility1`.
            if let target = rpeTarget {
                RPEPicker(title: RPEPicker.title(exercise: target.exercise.name, setIndex: target.index),
                          spokenTitle: RPEPicker.spokenTitle(exercise: target.exercise.name, setIndex: target.index),
                          selection: target.set.rpe, explainsReserve: !target.exercise.tracksDuration, onSelect: { rpe in
                    rpeSet = nil
                    Task { await model.setRPE(rpe, set: target.set.id) }
                }, onClose: { rpeSet = nil })
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            } else if let focus = model.focus, let target = target(of: focus.set) {
                NumericKeypad(
                    title: NumericKeypad.title(exercise: target.exercise.name, setIndex: target.index, field: focus.kind,
                                               loadKind: target.exercise.loadKind),
                    spokenTitle: NumericKeypad.spokenTitle(exercise: target.exercise.name, setIndex: target.index,
                                                           field: focus.kind, loadKind: target.exercise.loadKind),
                    field: focus.kind, increment: target.exercise.incrementKg,
                    onKey: { key in Task { await press(key, field: focus.kind) } }, onClose: { model.focus(nil) })
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            } else if model.session.isDone {
                finishDock
                    .pulseTransition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .pulseAnimation(.spring(response: 0.4, dampingFraction: 0.82), value: model.session.rest?.startedAt)
        .pulseAnimation(.spring(response: 0.4, dampingFraction: 0.82), value: model.session.isDone)
    }

    /// All sets are validated: « Terminer la séance » comes under the thumb, under the rest that is still running, in addition to
    /// the header button.
    private var finishDock: some View {
        let palette = PulsePalette.accent(for: theme)
        return Button(action: onFinish) {
            Label(String(localized: "Terminer la séance", bundle: .module), systemImage: "flag.checkered")
                .font(.headline)
                .foregroundStyle(Color(palette.accentInk))
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(Color(palette.accent), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.96))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityIdentifier(LiveSessionIdentifiers.finishDock)
    }

    /// A keypad key; the field's new value is said to VoiceOver on input, before saving, at low priority so as not to cut off
    /// « Repos terminé ».
    private func press(_ key: KeypadInput.Key, field: KeypadField.Kind) async {
        await model.keypadKey(key) { before, after in
            if let text = NumericKeypad.keypadAnnouncement(key: key, before: before, after: after, field: field) {
                PulseAnnouncement.post(text, priority: .low)
            }
        }
    }

    private struct SetTarget {
        var exercise: LiveExercise
        var set: LiveSet
        var index: Int
    }

    private var rpeTarget: SetTarget? {
        rpeSet.flatMap(target(of:))
    }

    private func target(of setID: UUID) -> SetTarget? {
        for exercise in model.session.exercises {
            if let index = exercise.sets.firstIndex(where: { $0.id == setID }) {
                return SetTarget(exercise: exercise, set: exercise.sets[index], index: index)
            }
        }
        return nil
    }
}

private extension View {
    /// The space between two cards; the Mac list, where the tests run, does not have this setting.
    func liveSectionSpacing() -> some View {
        #if os(iOS)
        listSectionSpacing(LiveExerciseCard.cardSpacing)
        #else
        self
        #endif
    }
}

extension View {
    /// The space under an exercise card: tight between two members of a superset.
    func liveCardSpacing(_ spacing: CGFloat) -> some View {
        #if os(iOS)
        listSectionSpacing(spacing)
        #else
        self
        #endif
    }
}
