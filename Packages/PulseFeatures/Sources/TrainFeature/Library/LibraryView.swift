import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The exercise library (spec M4 §10.1): search by name, muscle or equipment, muscle groups on a line and
/// fine filters in a sheet, then « Favoris », « Récents » and the rest; with a search, a single list ordered by
/// relevance. The star of each row marks the exercise as a favorite.
/// When browsing, tapping a row opens the detail screen (the screen must be in a navigation stack); when picking, `onPick` receives
/// the exercises in the order of the taps.
public struct LibraryView: View {
    @State private var model: LibraryModel
    private let onPick: ([ExerciseReference]) -> Void
    @State private var opened: ExerciseReference?
    @State private var isCreating = false
    /// The name given to the creation form: the search left without results, or nothing.
    @State private var creationName = ""
    /// An exercise created in single choice, to return once the form is closed: two sheet dismissals at the same time
    /// get lost.
    @State private var picksAfterCreation = false

    /// The screen keeps the model: the first one received wins, as `@State` works.
    public init(model: LibraryModel, onPick: @escaping ([ExerciseReference]) -> Void = { _ in }) {
        _model = State(initialValue: model)
        self.onPick = onPick
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                LibraryFilterBar(model: model)
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                list
                // With no result, the search already offers to create the exercise searched for.
                if !(model.isSearching && model.results.isEmpty) {
                    Button(String(localized: "Créer un exercice", bundle: .module)) { create(named: "") }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, PulseSpacing.md)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .background(PulsePalette.background)
        .navigationTitle(String(localized: "Exercices", bundle: .module))
        .pulseInlineTitle()
        .searchable(text: $model.query, prompt: String(localized: "Nom, muscle ou matériel", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { create(named: "") } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "Créer un exercice", bundle: .module))
                .accessibilityIdentifier(TrainIdentifiers.libraryCreate)
            }
        }
        .pulseDockedAction(isPresented: model.mode == .pick(multiple: true)) { confirmButton }
        .navigationDestination(item: $opened) { reference in
            ExerciseSheetView(model: model.sheet(for: reference))
        }
        .onChange(of: opened) { _, now in
            // The star may have changed in the detail screen just closed.
            if now == nil { Task { await model.reloadFavorites() } }
        }
        .sheet(isPresented: $isCreating, onDismiss: pickCreated) {
            NavigationStack {
                CustomExerciseForm(model: model.creator(name: creationName), onSaved: { saved in Task { await didCreate(saved) } })
            }
        }
        .pulseAnnounceError(model.errorMessage)
        .task { await model.load() }
    }

    // MARK: - List

    @ViewBuilder
    private var list: some View {
        let outcome = model.outcome
        let results = outcome.exercises
        let searched = model.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if results.isEmpty {
            emptyState(searched: searched)
        } else if model.isSearching || !model.filter.isEmpty {
            Text(outcome.isApproximate
                    ? String(localized: "Rien d'exact pour « \(searched) ». Exercices proches :", bundle: .module)
                    : TrainText.exercises(results.count))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .padding(.top, PulseSpacing.xs)
                .accessibilityAddTraits(.updatesFrequently)
        }
        if model.isSearching {
            // A search orders by relevance: no sections, which would break the order.
            rows(results)
        } else {
            let favorites = results.filter { model.isFavorite($0.reference) }
            let recents = results.filter { !model.isFavorite($0.reference) && model.isRecent($0.reference) }
            let others = results.filter { !model.isFavorite($0.reference) && !model.isRecent($0.reference) }
            section(String(localized: "Favoris", bundle: .module), favorites)
            section(String(localized: "Récents", bundle: .module), recents)
            section(favorites.isEmpty && recents.isEmpty ? String(localized: "Tous les exercices", bundle: .module)
                        : String(localized: "Autres exercices", bundle: .module), others)
        }
    }

    /// Nothing matches: the filters hint if they empty the list, then the creation of the exercise searched for.
    @ViewBuilder
    private func emptyState(searched: String) -> some View {
        Text(String(localized: "Aucun exercice ne correspond.", bundle: .module))
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text2)
            .padding(.top, PulseSpacing.sm)
        if !model.filter.isEmpty {
            let withoutFilters = model.countWithoutFilters
            if withoutFilters > 0 {
                Text(String(localized: "\(TrainText.exercises(withoutFilters)) sans les filtres.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
            Button(String(localized: "Retirer les filtres", bundle: .module)) { model.clearFilters() }
                .buttonStyle(SecondaryButtonStyle())
        }
        if !searched.isEmpty {
            Button(String(localized: "Créer « \(searched) »", bundle: .module)) { create(named: searched) }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityLabel(String(localized: "Créer l'exercice \(searched)", bundle: .module))
                .accessibilityIdentifier(TrainIdentifiers.libraryCreateFromSearch)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ exercises: [ExerciseInfo]) -> some View {
        if !exercises.isEmpty {
            PulseSectionHeader(title)
            rows(exercises)
        }
    }

    /// A list to browse: the rows in a single card, separated by a divider. Nothing without an exercise, no empty card.
    /// The card is lazy: the library has more than a hundred exercises, each with its illustration.
    @ViewBuilder
    private func rows(_ exercises: [ExerciseInfo]) -> some View {
        if !exercises.isEmpty {
            PulseLazyListCard(exercises) { exercise in
                ExerciseRow(info: exercise, oneRepMax: model.oneRepMax(for: exercise.reference), mode: model.mode,
                            isSelected: model.selection.contains(exercise.reference),
                            isFavorite: model.isFavorite(exercise.reference),
                            onFavorite: { Task { await model.toggleFavorite(exercise.reference) } },
                            action: { touch(exercise.reference) })
            }
        }
    }

    private func create(named name: String) {
        creationName = name
        isCreating = true
    }

    /// A created exercise is chosen in picking mode; in single choice, it is returned as soon as the form is closed.
    private func didCreate(_ exercise: UserExercise) async {
        guard await model.didCreate(exercise) else { return }
        picksAfterCreation = true
        if !isCreating { pickCreated() }
    }

    /// Returns the exercise created in single choice, only once, whatever the order between the dismissal and the save.
    private func pickCreated() {
        guard picksAfterCreation else { return }
        picksAfterCreation = false
        onPick(model.confirm())
    }

    private func touch(_ reference: ExerciseReference) {
        switch model.mode {
        case .browse:
            opened = reference
        case .pick(multiple: true):
            model.toggle(reference)
        case .pick(multiple: false):
            model.toggle(reference)
            onPick(model.confirm())
        }
    }

    // MARK: - Picking

    /// The add button, anchored at the bottom in multiple choice only.
    private var confirmButton: some View {
        let count = model.selection.count
        return Button(TrainText.addSelectionTitle(count: count)) {
            onPick(model.confirm())
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityLabel(TrainText.addSelectionSpoken(count: count))
        .disabled(count == 0)
    }
}

/// A `PulseListCard` row: name, « groupe · matériel · 1RM », a chevron (browsing) or a checkmark (picking), then
/// the favorite star, a separate button. The whole row, except the star, is tappable: the margins are in the button.
private struct ExerciseRow: View {
    let info: ExerciseInfo
    let oneRepMax: Double?
    let mode: LibraryMode
    let isSelected: Bool
    let isFavorite: Bool
    let onFavorite: () -> Void
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            mainButton
            FavoriteStar(name: info.name, isFavorite: isFavorite, action: onFavorite)
                .accessibilityIdentifier(TrainIdentifiers.exerciseFavoritePrefix + info.id.identifier)
        }
        .padding(.trailing, PulseSpacing.xxs)
        .frame(maxWidth: .infinity, minHeight: PulseMetrics.minTapTarget)
        // When picking, the checked row takes the light background of `pulseListRow(tinted:)`, edge to edge of the card.
        .background(isSelected ? PulsePalette.surface2.opacity(0.7) : Color.clear)
    }

    private var mainButton: some View {
        Button(action: action) {
            HStack(spacing: PulseSpacing.md) {
                ExerciseIllustrationChip(illustration: info.illustration, equipment: info.equipment,
                                         fallbackSystemName: info.pattern.symbolName)
                VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                    Text(info.name)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .padding(.vertical, PulseSpacing.md)
            // The margin of `PulseListCard` rows: the text lines up with that of the other row cards.
            .padding(.leading, PulseMetrics.spacing)
            .padding(.trailing, PulseSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(info.name), \(spokenSubtitle)", bundle: .module))
        .accessibilityValue(isFavorite ? String(localized: "Favori", bundle: .module) : "")
        .accessibilityHint(hint)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(TrainIdentifiers.exerciseRowPrefix + info.id.identifier)
    }

    @ViewBuilder
    private var trailing: some View {
        if mode == .browse {
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.muted)
                .accessibilityHidden(true)
        } else {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isSelected ? PulsePalette.text : PulsePalette.muted)
                .accessibilityHidden(true)
        }
    }

    /// « Pectoraux · barre · 1RM 65 kg ».
    private var subtitle: String {
        TrainText.exerciseRowSubtitle(group: info.group.localizedName, equipment: info.equipment.localizedName, oneRepMax: oneRepMax)
    }

    /// « Pectoraux, barre, maximum estimé 65 kilos ».
    private var spokenSubtitle: String {
        TrainText.exerciseRowSubtitleSpoken(group: info.group.localizedName, equipment: info.equipment.localizedName,
                                            oneRepMax: oneRepMax)
    }

    private var hint: String {
        mode == .browse
            ? String(localized: "Ouvre la fiche de l'exercice", bundle: .module)
            : String(localized: "Ajoute l'exercice au choix ou l'en retire", bundle: .module)
    }
}

private extension ExerciseReference {
    var identifier: String {
        switch self {
        case .content(let id): id
        case .user(let id): id.uuidString
        }
    }
}
