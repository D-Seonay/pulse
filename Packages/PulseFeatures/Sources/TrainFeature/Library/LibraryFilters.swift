import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The top of the library: the « Filtres » button, which shows the number of criteria set, then the muscle groups on
/// a scrolling line; below, each criterion set, removable with a tap, and « Tout effacer ».
struct LibraryFilterBar: View {
    @Bindable var model: LibraryModel
    @State private var isFiltering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PulseSpacing.sm) {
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
                    // A group already chosen (on return from a detail screen) stays visible, even at the end of the line.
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

    /// The criteria set in addition to the group, each with its cross.
    private var activeCriteria: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PulseSpacing.sm) {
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
                        .padding(.horizontal, PulseSpacing.md)
                        .frame(minHeight: 36)
                        .background(PulsePalette.surface2, in: Capsule())
                        // The 44 pt target sits inside the label: space added outside a plain button does not take taps.
                        .frame(minHeight: PulseMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Retirer le filtre \(criterion.label)", bundle: .module))
                }
                Button { model.clearFilters() } label: {
                    Text(String(localized: "Tout effacer", bundle: .module))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PulsePalette.text2)
                        .padding(.horizontal, PulseSpacing.xs)
                        .frame(minHeight: PulseMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, PulseMetrics.spacing)
        }
        .padding(.horizontal, -PulseMetrics.spacing)
    }
}

/// A pill of the scrolling row: the single pill of the app (`PillButtonStyle`), filled when chosen. The row
/// scrolls in its horizontal `ScrollView`; the pill keeps the width of its text, on a single line.
private struct LibraryChip: View {
    let label: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        // No `PulseHaptics.selection()` here: the style already vibrates on press, and two feedbacks for one tap is one too many.
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PillButtonStyle(prominent: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Criteria set

/// A criterion set in addition to the group, as the criteria row shows and removes it.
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

// MARK: - Filters sheet

/// The fine filters: a specific muscle (those of the chosen group, or all), one or more pieces of equipment, compound or
/// isolation movement, one side at a time, favorites only. The list updates behind it; the bottom button says how many
/// remain, or offers to reset the filters when no exercise passes.
struct LibraryFiltersSheet: View {
    @Bindable var model: LibraryModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PulseSpacing.xl) {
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
                    VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                        toggle(String(localized: "Un côté à la fois", bundle: .module), isOn: $model.filter.unilateralOnly)
                        toggle(String(localized: "Seulement mes favoris", bundle: .module), isOn: $model.filter.favoritesOnly)
                    }
                }
                .padding(PulseMetrics.spacing)
            }
            .background(PulsePalette.background)
            .pulseDockedAction { resultsButton }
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

    /// « Voir 12 exercices » closes the sheet. With no result, it resets the sheet's filters if there are any, otherwise it
    /// closes the sheet and says so.
    private var resultsButton: some View {
        let canReset = model.filter.refinementCount > 0
        let resets = model.results.isEmpty && canReset
        return Button(TrainText.libraryResultsAction(count: model.results.count, canReset: canReset)) {
            if resets { resetRefinements() } else { dismiss() }
        }
        .buttonStyle(PrimaryButtonStyle())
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
        .frame(maxWidth: .infinity, minHeight: PulseMetrics.minTapTarget, alignment: .leading)
    }

    /// The muscles of the chosen group, or all without a group.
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

    /// Removes the criteria of the sheet and keeps the group chosen in the row.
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
