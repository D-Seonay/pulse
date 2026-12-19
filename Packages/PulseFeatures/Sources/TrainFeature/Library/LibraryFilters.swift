import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le haut de la bibliothèque : le bouton « Filtres », qui porte le nombre de critères posés, puis les groupes musculaires sur
/// une ligne qui défile ; en dessous, chaque critère posé, retirable d'un toucher, et « Tout effacer ».
struct LibraryFilterBar: View {
    @Bindable var model: LibraryModel
    @State private var isFiltering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filtersButton
                        LibraryChip(label: String(localized: "Tous", bundle: .module), isSelected: model.filter.coversAllMuscles) {
                            model.filter.select(group: nil)
                        }
                        ForEach(MuscleGroup.allCases, id: \.self) { group in
                            LibraryChip(label: group.localizedName, isSelected: model.filter.group == group) {
                                model.filter.select(group: model.filter.group == group ? nil : group)
                            }
                            .id(group)
                        }
                    }
                    .padding(.horizontal, PulseMetrics.spacing)
                }
                .onAppear {
                    // Un groupe déjà choisi (au retour d'une fiche) reste visible, même en fin de ligne.
                    if let group = model.filter.group { proxy.scrollTo(group, anchor: .center) }
                }
            }
            .padding(.horizontal, -PulseMetrics.spacing)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "Filtrer par groupe musculaire", bundle: .module))
            if model.filter.refinementCount > 0 {
                activeCriteria
            }
        }
        .sheet(isPresented: $isFiltering) {
            LibraryFiltersSheet(model: model)
        }
    }

    private var filtersButton: some View {
        let count = model.filter.refinementCount
        return LibraryChip(label: count == 0 ? String(localized: "Filtres", bundle: .module)
                               : String(localized: "Filtres · \(count)", bundle: .module),
                           systemImage: "line.3.horizontal.decrease", isSelected: count > 0) {
            isFiltering = true
        }
        .accessibilityLabel(count == 0 ? String(localized: "Filtres", bundle: .module)
                                : String(localized: "Filtres, \(count) actifs", bundle: .module))
        .accessibilityHint(String(localized: "Muscle, matériel, type d'exercice et favoris", bundle: .module))
        .accessibilityIdentifier(TrainIdentifiers.libraryFilters)
    }

    /// Les critères posés en plus du groupe, chacun avec sa croix.
    private var activeCriteria: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryCriterion.all(in: model.filter), id: \.self) { criterion in
                    Button { model.filter.remove(criterion) } label: {
                        HStack(spacing: 6) {
                            Text(criterion.label)
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(PulsePalette.surface2, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .accessibilityLabel(String(localized: "Retirer le filtre \(criterion.label)", bundle: .module))
                }
                Button(String(localized: "Tout effacer", bundle: .module)) { model.clearFilters() }
                    .buttonStyle(.plain)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, PulseMetrics.spacing)
        }
        .padding(.horizontal, -PulseMetrics.spacing)
    }
}

/// Une pilule de la rangée qui défile, au style des pilules de choix.
private struct LibraryChip: View {
    let label: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Button {
            action()
            PulseHaptics.selection()
        } label: {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                }
                Text(label)
                    .lineLimit(1)
            }
            .font(.footnote.weight(isSelected ? .heavy : .semibold))
            .foregroundStyle(isSelected ? Color(palette.accentInk) : PulsePalette.text2)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background {
                if isSelected {
                    Capsule().fill(Color(palette.accent))
                } else {
                    Capsule().strokeBorder(PulsePalette.ink.opacity(0.18), lineWidth: 1)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Critères posés

/// Un critère posé en plus du groupe, tel que la rangée des critères le montre et le retire.
enum LibraryCriterion: Hashable {
    case muscle(Muscle)
    case equipment(Equipment)
    case kind(ExerciseFilter.Kind)
    case unilateral
    case favorites

    static func all(in filter: ExerciseFilter) -> [LibraryCriterion] {
        var criteria: [LibraryCriterion] = []
        if let muscle = filter.muscle { criteria.append(.muscle(muscle)) }
        criteria += Equipment.allCases.filter(filter.equipment.contains).map(LibraryCriterion.equipment)
        if let kind = filter.kind { criteria.append(.kind(kind)) }
        if filter.unilateralOnly { criteria.append(.unilateral) }
        if filter.favoritesOnly { criteria.append(.favorites) }
        return criteria
    }

    var label: String {
        switch self {
        case .muscle(let muscle): muscle.localizedName
        case .equipment(let equipment): equipment.localizedName
        case .kind(let kind): kind.label
        case .unilateral: String(localized: "Un côté à la fois", bundle: .module)
        case .favorites: String(localized: "Favoris", bundle: .module)
        }
    }
}

extension ExerciseFilter {
    mutating func remove(_ criterion: LibraryCriterion) {
        switch criterion {
        case .muscle: muscle = nil
        case .equipment(let equipment): self.equipment.remove(equipment)
        case .kind: kind = nil
        case .unilateral: unilateralOnly = false
        case .favorites: favoritesOnly = false
        }
    }
}

extension ExerciseFilter.Kind {
    var label: String {
        switch self {
        case .compound: String(localized: "Polyarticulaire", bundle: .module)
        case .isolation: String(localized: "Mouvement isolé", bundle: .module)
        }
    }
}

// MARK: - Feuille des filtres

/// Les filtres fins : un muscle précis (ceux du groupe choisi, ou tous), un ou plusieurs matériels, polyarticulaire ou
/// mouvement isolé, un côté à la fois, favoris seulement. La liste se met à jour derrière ; le bouton du bas dit combien
/// restent, ou propose de réinitialiser les filtres quand aucun exercice ne passe.
struct LibraryFiltersSheet: View {
    @Bindable var model: LibraryModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    section(String(localized: "Muscle", bundle: .module)) {
                        ChoicePills(options: muscleOptions, selection: muscleSelection,
                                    groupLabel: String(localized: "Muscle", bundle: .module))
                    }
                    section(String(localized: "Matériel", bundle: .module)) {
                        MultiChoicePills(options: Equipment.allCases.map { ($0, $0.localizedName) }, selection: $model.filter.equipment,
                                         groupLabel: String(localized: "Matériel", bundle: .module))
                    }
                    section(String(localized: "Type d'exercice", bundle: .module)) {
                        ChoicePills(options: kindOptions, selection: kindSelection,
                                    groupLabel: String(localized: "Type d'exercice", bundle: .module))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        toggle(String(localized: "Un côté à la fois", bundle: .module), isOn: $model.filter.unilateralOnly)
                        toggle(String(localized: "Seulement mes favoris", bundle: .module), isOn: $model.filter.favoritesOnly)
                    }
                }
                .padding(PulseMetrics.spacing)
            }
            .background(PulsePalette.background)
            .safeAreaInset(edge: .bottom) { resultsButton }
            .navigationTitle(String(localized: "Filtres", bundle: .module))
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Réinitialiser", bundle: .module)) { resetRefinements() }
                        .disabled(model.filter.refinementCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "OK", bundle: .module)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// « Voir 12 exercices » ferme la feuille. Sans résultat, il réinitialise les filtres de la feuille s'il y en a, sinon il
    /// ferme la feuille et le dit.
    private var resultsButton: some View {
        let canReset = model.filter.refinementCount > 0
        let resets = model.results.isEmpty && canReset
        return Button(TrainText.libraryResultsAction(count: model.results.count, canReset: canReset)) {
            if resets { resetRefinements() } else { dismiss() }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(PulseMetrics.spacing)
        .background(.bar)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(title)
            content()
        }
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .foregroundStyle(PulsePalette.text)
        }
        .tint(PulsePalette.ink)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    /// Les muscles du groupe choisi, ou tous sans groupe.
    private var muscleOptions: [(value: MuscleChoice, label: String)] {
        let muscles = Muscle.allCases.filter { model.filter.group == nil || MuscleGroup($0) == model.filter.group }
        return [(MuscleChoice.all, String(localized: "Tous", bundle: .module))]
            + muscles.map { (MuscleChoice.muscle($0), $0.localizedName) }
    }

    private var muscleSelection: Binding<MuscleChoice?> {
        Binding(get: { model.filter.muscle.map(MuscleChoice.muscle) ?? .all },
                set: { choice in
                    if case .muscle(let muscle)? = choice { model.filter.muscle = muscle } else { model.filter.muscle = nil }
                })
    }

    private var kindOptions: [(value: KindChoice, label: String)] {
        [(KindChoice.all, String(localized: "Tous", bundle: .module))]
            + ExerciseFilter.Kind.allCases.map { (KindChoice.kind($0), $0.label) }
    }

    private var kindSelection: Binding<KindChoice?> {
        Binding(get: { model.filter.kind.map(KindChoice.kind) ?? .all },
                set: { choice in
                    if case .kind(let kind)? = choice { model.filter.kind = kind } else { model.filter.kind = nil }
                })
    }

    /// Retire les critères de la feuille et garde le groupe choisi dans la rangée.
    private func resetRefinements() {
        model.filter = ExerciseFilter(group: model.filter.group)
    }
}

private enum MuscleChoice: Hashable {
    case all
    case muscle(Muscle)
}

private enum KindChoice: Hashable {
    case all
    case kind(ExerciseFilter.Kind)
}
