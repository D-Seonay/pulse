import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La bibliothèque d'exercices (spec M4 §10.1) : recherche par nom, muscle ou matériel, groupes musculaires sur une ligne et
/// filtres fins dans une feuille, puis « Favoris », « Récents » et le reste ; avec une recherche, une seule liste rangée par
/// pertinence. L'étoile de chaque ligne met l'exercice en favori.
/// En consultation, toucher une ligne ouvre la fiche (l'écran doit être dans une pile de navigation) ; en choix, `onPick` reçoit
/// les exercices dans l'ordre des touches.
public struct LibraryView: View {
    @State private var model: LibraryModel
    private let onPick: ([ExerciseReference]) -> Void
    @State private var opened: ExerciseReference?
    @State private var isCreating = false
    /// Le nom donné au formulaire de création : la recherche restée sans résultat, ou rien.
    @State private var creationName = ""
    /// Un exercice créé en choix unique, à rendre une fois le formulaire refermé : deux fermetures de feuille en même temps se
    /// perdent.
    @State private var picksAfterCreation = false

    /// Le modèle est gardé par l'écran : le premier reçu l'emporte, comme le veut `@State`.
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
                // Sans résultat, la recherche propose déjà de créer l'exercice cherché.
                if !(model.isSearching && model.results.isEmpty) {
                    Button(String(localized: "Créer un exercice", bundle: .module)) { create(named: "") }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 12)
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
        .safeAreaInset(edge: .bottom) { confirmBar }
        .navigationDestination(item: $opened) { reference in
            ExerciseSheetView(model: model.sheet(for: reference))
        }
        .onChange(of: opened) { _, now in
            // L'étoile a pu changer dans la fiche refermée.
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

    // MARK: - Liste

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
                .padding(.top, 4)
                .accessibilityAddTraits(.updatesFrequently)
        }
        if model.isSearching {
            // Une recherche range par pertinence : pas de sections, qui casseraient l'ordre.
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

    /// Rien ne correspond : la piste des filtres s'ils vident la liste, puis la création de l'exercice cherché.
    @ViewBuilder
    private func emptyState(searched: String) -> some View {
        Text(String(localized: "Aucun exercice ne correspond.", bundle: .module))
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text2)
            .padding(.top, 8)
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
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(PulsePalette.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            rows(exercises)
        }
    }

    private func rows(_ exercises: [ExerciseInfo]) -> some View {
        ForEach(exercises) { exercise in
            ExerciseRow(info: exercise, oneRepMax: model.oneRepMax(for: exercise.reference), mode: model.mode,
                        isSelected: model.selection.contains(exercise.reference),
                        isFavorite: model.isFavorite(exercise.reference),
                        onFavorite: { Task { await model.toggleFavorite(exercise.reference) } },
                        action: { touch(exercise.reference) })
        }
    }

    private func create(named name: String) {
        creationName = name
        isCreating = true
    }

    /// Un exercice créé est choisi en mode choix ; en choix unique, il est rendu dès que le formulaire est refermé.
    private func didCreate(_ exercise: UserExercise) async {
        guard await model.didCreate(exercise) else { return }
        picksAfterCreation = true
        if !isCreating { pickCreated() }
    }

    /// Rend l'exercice créé en choix unique, une seule fois, quel que soit l'ordre entre la fermeture et l'enregistrement.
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

    // MARK: - Choix

    /// Le bouton d'ajout, en choix multiple seulement.
    @ViewBuilder
    private var confirmBar: some View {
        if model.mode == .pick(multiple: true) {
            let count = model.selection.count
            Button(TrainText.addSelectionTitle(count: count)) {
                onPick(model.confirm())
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityLabel(TrainText.addSelectionSpoken(count: count))
            .disabled(count == 0)
            .padding(PulseMetrics.spacing)
            .background(.bar)
        }
    }
}

/// Une ligne : nom, « groupe · matériel · 1RM », un chevron (consultation) ou une coche (choix), puis l'étoile du favori,
/// bouton à part.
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
        .padding(.trailing, 2)
        .frame(minHeight: 44)
        .background(PulsePalette.surface, in: shape)
        .overlay(shape.strokeBorder(isSelected ? PulsePalette.text2 : PulsePalette.line))
    }

    private var mainButton: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ExerciseIllustrationChip(illustration: info.illustration, equipment: info.equipment,
                                         fallbackSystemName: info.pattern.symbolName)
                VStack(alignment: .leading, spacing: 2) {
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
            .padding([.vertical, .leading], 12)
            .padding(.trailing, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(info.name), \(spokenSubtitle)", bundle: .module))
        .accessibilityValue(isFavorite ? String(localized: "Favori", bundle: .module) : "")
        .accessibilityHint(hint)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(TrainIdentifiers.exerciseRowPrefix + info.id.identifier)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous)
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
