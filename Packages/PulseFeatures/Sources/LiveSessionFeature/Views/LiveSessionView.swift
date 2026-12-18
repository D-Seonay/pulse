import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// L'écran de la séance en direct (spec M4 §14, §15.1) : noir pur, l'en-tête, une carte par exercice, puis en bas le bandeau de
/// repos et le clavier intégré (ou les pilules du RPE). `onFinish` et `onAbandon` ouvrent les confirmations de l'appelant.
public struct LiveSessionView: View {
    private let model: LiveSessionModel
    private let onFinish: () -> Void
    private let onAbandon: () -> Void
    private let onMinimize: (() -> Void)?
    private let showsPhotoButton: Bool
    @State private var rpeSet: UUID?
    @State private var isAddingExercise = false
    /// Le balayage à la deuxième série, puis « Valider » sur la Live Activity à une séance suivante (issue #100) : une astuce
    /// au plus par ouverture de l'écran.
    @State private var tipPlace = PulseTipPlace(.ordered) {
        SwipeSetTip()
        LiveActivityTip()
    }
    @Environment(\.pulseTheme) private var theme

    /// `showsPhotoButton` est faux quand le récap, qui a la section Photos, est ouvert par-dessus : un seul des deux écrans
    /// poste les annonces VoiceOver des photos. `onMinimize` ajoute le chevron qui réduit l'écran sans finir la séance.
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
        // Les paramètres des astuces gardent leur valeur tout le lancement : l'écran fermé, aucune ne reste éligible.
        .onDisappear {
            SwipeSetTip.isEligible = false
            LiveActivityTip.isEligible = false
        }
        .background(PulsePalette.liveBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomPanel }
        .pulseAnimation(.snappy(duration: 0.2), value: model.focus)
        .pulseAnimation(.snappy(duration: 0.2), value: rpeSet)
        .pulseAnnounceError(model.errorMessage)
        // Le bandeau de repos est lu après toute la liste : son début et sa fin sont annoncés, une fois chacun.
        .pulseAnnounceOnce(restAnnouncement?.text, id: restAnnouncement?.event)
        .sheet(isPresented: $isAddingExercise) { library }
        // Le minuteur de repos en plein écran (issue #184), ouvert par l'anneau du bandeau ou le réglage automatique.
        .restFullScreenCover(isPresented: isShowingRestFullScreen) { RestFullScreen(model: model) }
        .preferredColorScheme(.dark)
    }

    /// Une fermeture par la vue (`dismiss()`) retire aussi la demande du modèle.
    private var isShowingRestFullScreen: Binding<Bool> {
        Binding(get: { model.isRestFullScreen }, set: { if !$0 { model.closeRestFullScreen() } })
    }

    // MARK: Liste

    private var exerciseList: some View {
        ScrollViewReader { proxy in
            List {
                // L'astuce défile avec la liste, en première rangée : elle ne décale pas l'écran sous le pouce.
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
            // Une série ajoutée ou supprimée, un exercice déplacé, une astuce qui arrive : les lignes glissent au lieu de sauter.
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

    /// Les astuces de la séance suivent ses séries, à chaque ouverture de l'écran et à chaque série validée ou rouverte.
    private func updateTipEligibility() {
        SwipeSetTip.isEligible = LiveSessionTipRules.swipeSet(in: model.session)
        LiveActivityTip.isEligible = LiveSessionTipRules.liveActivity(in: model.session,
                                                                     activitiesEnabled: LiveSessionTipRules.activitiesEnabled)
    }

    /// Ce qui change la forme de la liste : l'ordre des exercices et de leurs séries.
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

    // MARK: Bas de l'écran

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            if let rest = model.session.rest {
                RestBanner(model: model, rest: rest)
                    .pulseTransition(.move(edge: .bottom).combined(with: .opacity))
            }
            // Le clavier et les pilules restent utilisables : leur texte s'arrête à `accessibility1`.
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

    /// Toutes les séries sont validées : « Terminer la séance » vient sous le pouce, sous le repos qui court encore, en plus du
    /// bouton de l'en-tête.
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

    /// Une touche du clavier ; la nouvelle valeur du champ est dite à VoiceOver dès la saisie, avant l'enregistrement, en
    /// priorité basse pour ne pas couper « Repos terminé ».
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
    /// L'espace entre deux cartes ; la liste du Mac, où les tests tournent, n'a pas ce réglage.
    func liveSectionSpacing() -> some View {
        #if os(iOS)
        listSectionSpacing(LiveExerciseCard.cardSpacing)
        #else
        self
        #endif
    }
}

extension View {
    /// L'espace sous une carte d'exercice : serré entre deux membres d'un super set.
    func liveCardSpacing(_ spacing: CGFloat) -> some View {
        #if os(iOS)
        listSectionSpacing(spacing)
        #else
        self
        #endif
    }
}
