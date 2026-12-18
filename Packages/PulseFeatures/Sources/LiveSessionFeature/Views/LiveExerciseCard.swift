import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// Un exercice : son en-tête (nom qui ouvre la fiche, « Dernière fois », ce que le jour a changé, RPE plafond, disques sur une
/// barre, menu), ses séries et « + Ajouter une série ». Une section de la liste, pour que le balayage supprime une série.
/// Les cartes d'un même super set se suivent de près, soudées par leurs coins intérieurs, avec une bande sur leur bord gauche.
struct LiveExerciseCard: View {
    /// Les incréments proposés, dans l'unité affichée : en kilos, puis en livres.
    nonisolated static let kilogramIncrementChoices: [Double] = [1, 1.25, 2, 2.5, 5, 10]
    nonisolated static let poundIncrementChoices: [Double] = [1, 2.5, 5, 10, 20]

    let model: LiveSessionModel
    let exercise: LiveExercise
    let index: Int
    let isLast: Bool
    /// La série à faire maintenant dans toute la séance, pour éclairer sa ligne si elle est dans cette carte.
    var upcomingSetID: UUID?
    @Binding var rpeSet: UUID?
    @State private var isShowingSheet = false
    @State private var isShowingPlates = false
    @State private var isReplacing = false
    @State private var isRemoving = false
    @State private var isEditingNote = false
    @State private var noteDraft = ""
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let superset = model.session.supersetPlace(of: exercise.id)
        let stripe = superset.map { _ in Color(PulsePalette.accent(for: theme).accent) }
        Section {
            header
                .listRowBackground(Self.background(top: true, superset: superset, stripe: stripe))
            if !LiveSetRow.usesStackedLayout(typeSize) {
                LiveColumnsHeader(loadKind: exercise.loadKind, tracksDuration: exercise.tracksDuration, asksRPE: exercise.asksRPE,
                                  showsLoad: exercise.showsLoad)
                    .listRowBackground(Self.background(superset: superset, stripe: stripe))
            }
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { position, set in
                LiveSetRow(model: model, exercise: exercise, exerciseIndex: index, set: set, index: position,
                           isUpcoming: set.id == upcomingSetID, rpeSet: $rpeSet)
                    .listRowBackground(Self.background(superset: superset, stripe: stripe))
                    .setSwipeActions(model: model, set: set)
            }
            addSetButton
                .listRowBackground(Self.background(bottom: true, superset: superset, stripe: stripe))
        }
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
        .liveCardSpacing(Self.spacingAfter(superset))
    }

    // MARK: En-tête

    /// The name and its buttons on one row, then the details across the whole card: squeezed beside the buttons, they wrapped
    /// every three words. At accessibility sizes the buttons move under the name.
    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return VStack(alignment: .leading, spacing: 4) {
            layout {
                Button {
                    isShowingSheet = true
                } label: {
                    Text(exercise.name)
                        .font(.headline)
                        // Un exercice fini s'efface d'un cran : l'œil va à ceux qui restent.
                        .foregroundStyle(exercise.isDone ? PulsePalette.text2 : PulsePalette.text)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Un titre : le rotor « Titres » saute d'un exercice à l'autre.
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(String(localized: "Ouvre la fiche de l'exercice", bundle: .module))
                HStack(spacing: 4) {
                    ExerciseProgressRing(done: exercise.doneSetCount, total: exercise.sets.count)
                        .frame(minWidth: 44, minHeight: LiveSetRow.targetHeight)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.progressSpokenText(done: exercise.doneSetCount, total: exercise.sets.count))
                    menu
                }
            }
            details
        }
        .pulseAnimation(.snappy(duration: 0.25), value: exercise.isDone)
        .padding(.horizontal, 12)
        .padding(.top, 4)
        // La fiche peut fixer, changer ou retirer l'objectif à long terme : la séance le relit à la fermeture.
        .sheet(isPresented: $isShowingSheet, onDismiss: refreshLongTermGoals, content: { exerciseSheet })
        .sheet(isPresented: $isReplacing) {
            ReplaceExerciseSheet(model: model, exercise: exercise)
        }
        .sheet(isPresented: $isShowingPlates) {
            PlateCalculatorSheet(model: model, exerciseID: exercise.id)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog(String(localized: "Retirer cet exercice ?", bundle: .module), isPresented: $isRemoving,
                            titleVisibility: .visible) {
            Button(String(localized: "Retirer", bundle: .module), role: .destructive) {
                Task { await model.removeExercise(exercise.id) }
            }
        } message: {
            Text(String(localized: "Ses séries sont retirées de la séance.", bundle: .module))
        }
        .confirmationDialog(String(localized: "Supprimer cette série validée ?", bundle: .module),
                            isPresented: isConfirmingSetDeletion, titleVisibility: .visible,
                            presenting: model.setAwaitingDeletion) { set in
            Button(String(localized: "Supprimer la série", bundle: .module), role: .destructive) {
                Task { await model.deleteSet(set) }
            }
        } message: { _ in
            Text(String(localized: "Elle est retirée de la séance avec ce qui a été saisi. Ça ne se défait pas.", bundle: .module))
        }
        .alert(String(localized: "Note", bundle: .module), isPresented: $isEditingNote) {
            TextField(String(localized: "Note de l'exercice", bundle: .module), text: $noteDraft)
            Button(String(localized: "Enregistrer", bundle: .module)) {
                let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await model.setNote(trimmed.isEmpty ? nil : trimmed, exercise: exercise.id) }
            }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        }
    }

    /// Vrai quand la série validée qui attend sa confirmation est dans cet exercice : une seule carte présente la boîte.
    private var isConfirmingSetDeletion: Binding<Bool> {
        Binding(get: { model.setAwaitingDeletion.map { pending in exercise.sets.contains { $0.id == pending } } ?? false },
                set: { if !$0 { model.cancelSetDeletion() } })
    }

    private var details: some View {
        LiveExerciseDetails(exercise: exercise, superset: model.session.supersetPlace(of: exercise.id),
                            movement: LiveMovement(reference: exercise.exercise, library: model.train.library),
                            onEditNote: editNote, onShowPlates: showsPlates ? { isShowingPlates = true } : nil) {
            Task { await model.restoreLoads(exercise: exercise.id) }
        }
    }

    private func editNote() {
        noteDraft = exercise.note ?? ""
        isEditingNote = true
    }

    /// The plate calculator, on barbell exercises (spec M4 §19.2): a titled button under the name, next to « Voir le
    /// mouvement ». On its own, its icon looked like the goal-reached target.
    private var showsPlates: Bool {
        exercise.isBarbell && exercise.loadKind == .external
    }

    private var menu: some View {
        Menu {
            Button(action: editNote) {
                Label(String(localized: "Note", bundle: .module), systemImage: "note.text")
            }
            // Sous-menu titré : en liste à plat, les poids s'affichaient sans dire à quoi ils servent. Une machine de cardio n'a
            // pas de charge, donc pas d'incrément.
            if exercise.showsLoad {
                Picker(selection: incrementBinding) {
                    Section(String(localized: "Pas des boutons − et + et des hausses de charge proposées", bundle: .module)) {
                        ForEach(Self.incrementChoices(), id: \.self) { Text(Self.incrementText($0)).tag($0) }
                    }
                } label: {
                    Label(String(localized: "Incrément de charge", bundle: .module), systemImage: "plusminus")
                }
                .pickerStyle(.menu)
            }
            if exercise.warmupPlan != nil {
                Picker(String(localized: "Échauffement", bundle: .module), selection: warmupBinding) {
                    Text(String(localized: "Automatique", bundle: .module)).tag(Int?.none)
                    Text(String(localized: "Aucun", bundle: .module)).tag(Int?.some(0))
                    Text(String(localized: "1 série", bundle: .module)).tag(Int?.some(1))
                    ForEach(2...3, id: \.self) { count in
                        Text(String(localized: "\(count) séries", bundle: .module)).tag(Int?.some(count))
                    }
                }
                .pickerStyle(.menu)
            }
            Button {
                isReplacing = true
            } label: {
                Label(String(localized: "Remplacer", bundle: .module), systemImage: "arrow.triangle.swap")
            }
            .disabled(!exercise.sets.contains { $0.setType != .warmup && $0.completedAt == nil })
            Button {
                Task { await model.moveExercise(exercise.id, by: -1) }
            } label: {
                Label(String(localized: "Monter", bundle: .module), systemImage: "arrow.up")
            }
            .disabled(index == 0)
            Button {
                Task { await model.moveExercise(exercise.id, by: 1) }
            } label: {
                Label(String(localized: "Descendre", bundle: .module), systemImage: "arrow.down")
            }
            .disabled(isLast)
            Button(role: .destructive) {
                isRemoving = true
            } label: {
                Label(String(localized: "Retirer", bundle: .module), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3)
                .foregroundStyle(PulsePalette.text2)
                .frame(width: LiveSetRow.targetHeight, height: LiveSetRow.targetHeight)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Options de \(exercise.name)", bundle: .module))
    }

    private var warmupBinding: Binding<Int?> {
        Binding(get: { exercise.warmupPlan?.maxCount },
                set: { count in Task { await model.setWarmupCount(count, exercise: exercise.id) } })
    }

    /// La valeur du menu est l'incrément en kilos ; en livres, celui de l'exercice coche le choix qui s'affiche pareil.
    private var incrementBinding: Binding<Double> {
        Binding(get: { Self.selectedIncrement(exercise.incrementKg) },
                set: { value in Task { await model.setIncrement(value, exercise: exercise.id) } })
    }

    private func refreshLongTermGoals() {
        Task { await model.refreshLongTermGoals() }
    }

    private var exerciseSheet: some View {
        NavigationStack {
            ExerciseSheetView(model: ExerciseSheetModel(environment: model.train, reference: exercise.exercise))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Fermer", bundle: .module)) { isShowingSheet = false }
                    }
                }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Ajouter

    private var addSetButton: some View {
        Button {
            Task { await model.addSet(exercise: exercise.id) }
        } label: {
            let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
            Text(String(localized: "+ Ajouter une série", bundle: .module))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(PulsePalette.accent(for: theme).accent))
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(shape.strokeBorder(PulsePalette.ink.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                .contentShape(shape)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 12)
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.97))
        .accessibilityLabel(Self.addSetSpokenText(exercise: exercise.name))
        .accessibilityIdentifier(LiveSessionIdentifiers.addSet)
    }
}

// MARK: - Textes

extension LiveExerciseCard {
    /// « RPE 7,5 max » : le plafond du jour.
    nonisolated static func rpeCapText(_ cap: Double) -> String {
        String(localized: "RPE \(PulseFormat.decimal(cap, maxFractionDigits: 1)) max", bundle: .module)
    }

    /// « +2,5 kg sur 1 série, 12 répétitions atteintes la dernière fois »: the day note without the exercise name, already
    /// written above it in the card. Progression reasons lead with the name (« Développé couché : … ») because Today lists
    /// them all together. A note that does not start with the name is kept as is.
    nonisolated static func dayNoteText(_ note: String, exercise name: String) -> String {
        guard !name.isEmpty, note.hasPrefix(name) else { return note }
        let separators = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":\u{00A0}\u{202F}"))
        let rest = note.dropFirst(name.count)
        guard rest.first.map({ String($0).rangeOfCharacter(from: separators) != nil }) == true else { return note }
        let trimmed = String(rest).trimmingCharacters(in: separators)
        guard let first = trimmed.first else { return note }
        return first.uppercased() + trimmed.dropFirst()
    }

    /// « Super set A2 » : la lettre du groupe dans la séance, la place de l'exercice dans le groupe.
    nonisolated static func supersetText(label: String) -> String {
        String(localized: "Super set \(label)", bundle: .module)
    }

    /// « 2 séries faites sur 5 », « Exercice terminé » : l'anneau de la carte dit en mots.
    nonisolated static func progressSpokenText(done: Int, total: Int) -> String {
        if total > 0 && done >= total { return String(localized: "Exercice terminé", bundle: .module) }
        return done == 1 ? String(localized: "1 série faite sur \(total)", bundle: .module)
            : String(localized: "\(done) séries faites sur \(total)", bundle: .module)
    }

    /// « Ajouter une série à Développé couché » : chaque carte a son bouton, VoiceOver dit lequel.
    nonisolated static func addSetSpokenText(exercise: String) -> String {
        String(localized: "Ajouter une série à \(exercise)", bundle: .module)
    }

    /// Les incréments proposés, en kilos : des kilos ronds en kilos, des livres rondes en livres.
    nonisolated static func incrementChoices(units: PulseUnits = .current) -> [Double] {
        switch units.weightUnit {
        case .kg: kilogramIncrementChoices
        case .lb: poundIncrementChoices.map { units.kilograms(displayed: $0) }
        }
    }

    /// Le choix du menu qui s'affiche comme l'incrément de l'exercice (2,5 kg coche « 5 lb ») ; l'incrément tel quel sinon.
    nonisolated static func selectedIncrement(_ incrementKg: Double, units: PulseUnits = .current) -> Double {
        let shown = units.displayedIncrement(kilograms: incrementKg)
        return incrementChoices(units: units).first { abs(units.displayedIncrement(kilograms: $0) - shown) < 0.001 } ?? incrementKg
    }

    /// « 2,5 kg », « 5 lb » : un incrément de charge (en kilos), dans l'unité affichée.
    nonisolated static func incrementText(_ incrementKg: Double, units: PulseUnits = .current) -> String {
        let amount = PulseFormat.decimal(units.displayedIncrement(kilograms: incrementKg), maxFractionDigits: 2)
        return String(localized: "\(amount) \(units.weightSymbol)", bundle: .module)
    }
}

/// Les titres des colonnes d'une carte, alignés sur les cellules de `LiveSetRow` : mêmes largeurs, qui suivent le texte.
private struct LiveColumnsHeader: View {
    let loadKind: LoadKind
    let tracksDuration: Bool
    /// Faux quand l'exercice ne demande pas le RPE : la colonne disparaît, comme sa case.
    var asksRPE = true
    /// Faux pour une machine de cardio : pas de colonne de charge, une colonne de distance après la durée.
    var showsLoad = true
    @ScaledMetric(relativeTo: .title2) private var weightWidth = LiveSetRow.weightWidth
    @ScaledMetric(relativeTo: .title2) private var valueWidth = LiveSetRow.valueWidth
    @ScaledMetric(relativeTo: .title2) private var rpeWidth = LiveSetRow.rpeWidth

    var body: some View {
        HStack(spacing: 6) {
            Text(String(localized: "Série", bundle: .module)).frame(width: LiveSetRow.badgeWidth)
            Text(String(localized: "Précédent", bundle: .module)).frame(maxWidth: .infinity)
            if showsLoad {
                Text(LiveSetRow.weightColumnTitle(for: loadKind)).frame(width: weightWidth)
            }
            Text(tracksDuration ? String(localized: "Durée", bundle: .module) : String(localized: "Reps", bundle: .module))
                .frame(width: valueWidth)
            if !showsLoad {
                Text(PulseUnits.current.distanceSymbol).frame(width: weightWidth)
            }
            if asksRPE {
                Text(String(localized: "RPE", bundle: .module)).frame(width: rpeWidth)
            }
            Color.clear.frame(width: LiveSetRow.targetHeight, height: 1)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(PulsePalette.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, LiveSetRow.horizontalPadding)
        .padding(.vertical, 2)
        .accessibilityHidden(true)
    }
}

private extension View {
    /// Les balayages d'une série. De gauche à droite : valide la série (ou la dévalide), comme la coche ; un balayage complet
    /// suffit. De droite à gauche : supprime, poubelle rouge sur fond sombre. Une série validée ne part pas d'un balayage
    /// complet et demande une confirmation : sa suppression ne se défait pas (issue #330). Un balayage fait ferme l'astuce qui
    /// l'explique (issue #100).
    func setSwipeActions(model: LiveSessionModel, set: LiveSet) -> some View {
        let isDone = set.completedAt != nil
        return swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                LiveSessionTips.performed(.swipeSet)
                Task { await model.tap(set: set.id) }
            } label: {
                LiveSwipeIcon(isDone ? "arrow.uturn.backward" : "checkmark",
                              title: isDone ? String(localized: "Annuler la validation", bundle: .module)
                                  : String(localized: "Valider la série", bundle: .module),
                              color: isDone ? PulsePalette.text : PulsePalette.liveBackground)
            }
            .tint(isDone ? PulsePalette.surface2 : PulsePalette.ok)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: !isDone) {
            Button(role: .destructive) {
                LiveSessionTips.performed(.swipeSet)
                Task { await model.requestDeleteSet(set.id) }
            } label: {
                LiveSwipeIcon("trash", title: String(localized: "Supprimer la série", bundle: .module),
                              color: PulsePalette.signal)
            }
            .tint(PulsePalette.surface2)
        }
    }
}
