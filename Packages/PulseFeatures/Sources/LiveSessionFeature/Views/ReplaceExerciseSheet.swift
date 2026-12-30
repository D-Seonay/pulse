import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// Replace an exercise (spec M4 §19.3, mockup `remplacer`): the reason, then three alternatives of the same movement with
/// their proposed load, or an exercise searched in the library. Validated sets stay on the original exercise.
struct ReplaceExerciseSheet: View {
    let model: LiveSessionModel
    let exercise: LiveExercise
    /// « Machine occupée », the most common reason, is chosen by default: the alternatives show right away.
    @State private var reason: ReplacementReason? = .machineBusy
    @State private var options: [ReplacementOption] = []
    @State private var isLoading = false
    @State private var isSearching = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                    Text(String(localized: "Pourquoi changer ?", bundle: .module))
                        .pulseEyebrow()
                    ChoicePills(options: ReplacementReason.allCases.map { ($0, Self.label(for: $0)) }, selection: $reason)
                    if reason != nil {
                        alternatives
                    }
                    Text(String(localized: "Les séries déjà validées restent sur \(exercise.name).", bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.muted)
                }
                .padding(PulseMetrics.spacing)
            }
            .background(PulsePalette.background)
            .navigationTitle(String(localized: "Remplacer", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { dismiss() }
                }
            }
        }
        .task(id: reason) { await loadOptions() }
        .sheet(isPresented: $isSearching) { library }
        // Like the live screen and its library: the session stays black (spec M4 §14.2).
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var alternatives: some View {
        PulseSectionHeader(String(localized: "Alternatives", bundle: .module))
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Self.loadingSpokenText)
        } else if options.isEmpty {
            Text(String(localized: "Pas d'alternative avec ton matériel. Cherche un autre exercice.", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
        }
        ForEach(options) { option in
            Button {
                // Only one replacement goes through: a second tap before the sheet closes does nothing (issue #204).
                guard !model.isReplacing else { return }
                Task {
                    await model.replace(exercise.id, with: option.exercise)
                    dismiss()
                }
            } label: {
                ReplacementRow(info: option.info, detail: Self.proposalText(option.exercise))
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(model.isReplacing)
            .accessibilityLabel(Self.optionSpokenLabel(name: option.info.name, replacement: option.exercise))
            .accessibilityHint(String(localized: "Remplace \(exercise.name) pour les séries restantes", bundle: .module))
        }
        Button {
            isSearching = true
        } label: {
            Label(String(localized: "Chercher un autre exercice", bundle: .module), systemImage: "magnifyingglass")
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(model.isReplacing)
    }

    private var library: some View {
        NavigationStack {
            // Exercises already done or replaced in the session are not offered.
            LibraryView(model: LibraryModel(environment: model.train, mode: .pick(multiple: false),
                                            excluding: model.usedExercises)) { references in
                isSearching = false
                guard let picked = references.first, let reason, !model.isReplacing else { return }
                Task {
                    await model.replace(exercise.id, withPicked: picked, reason: reason)
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { isSearching = false }
                }
            }
        }
    }

    private func loadOptions() async {
        guard let reason else { return }
        // The alternatives of the previous reason go away under the spinner: a tap on one of them would replace the
        // exercise with an alternative chosen for another reason.
        options = []
        isLoading = true
        options = await model.replacementOptions(for: exercise.id, reason: reason)
        isLoading = false
    }

    // MARK: Texts

    nonisolated static func label(for reason: ReplacementReason) -> String {
        switch reason {
        case .machineBusy: String(localized: "Machine occupée", bundle: .module)
        case .pain: String(localized: "Douleur", bundle: .module)
        case .other: String(localized: "Autre", bundle: .module)
        }
    }

    /// « 2 séries · 24 kg × 10 · charge estimée »; with no load, the reps alone.
    nonisolated static func proposalText(_ replacement: LiveExercise) -> String {
        let working = replacement.sets.filter { $0.setType != .warmup }
        let count = working.count == 1 ? String(localized: "1 série", bundle: .module)
            : String(localized: "\(working.count) séries", bundle: .module)
        guard let first = working.first else { return count }
        var parts = [count]
        if let weight = first.proposed.weightKg, let reps = first.proposed.reps {
            parts.append(String(localized: "\(PulseUnits.current.weight(weight, maxFractionDigits: 2)) × \(reps)", bundle: .module))
        } else if let reps = first.proposed.reps {
            parts.append(String(localized: "\(reps) répétitions", bundle: .module))
        }
        if replacement.lastTimeText == nil, first.proposed.weightKg != nil {
            parts.append(String(localized: "charge estimée", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }

    /// « Chargement des alternatives »: what the wait spinner does.
    nonisolated static var loadingSpokenText: String {
        String(localized: "Chargement des alternatives", bundle: .module)
    }

    /// « 2 séries, 24 kilos, 10 répétitions, charge estimée »: `proposalText` said in words.
    nonisolated static func proposalSpokenText(_ replacement: LiveExercise) -> String {
        let working = replacement.sets.filter { $0.setType != .warmup }
        var parts = [PulseSpoken.count(working.count, singular: String(localized: "série", bundle: .module),
                                       plural: String(localized: "séries", bundle: .module))]
        guard let first = working.first else { return parts[0] }
        if let weight = first.proposed.weightKg { parts.append(LiveSetRow.kilos(weight)) }
        if let reps = first.proposed.reps { parts.append(PulseSpoken.repetitions(reps)) }
        if replacement.lastTimeText == nil, first.proposed.weightKg != nil {
            parts.append(String(localized: "charge estimée", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    /// « Développé haltères, 2 séries, 24 kilos, 10 répétitions, charge estimée ».
    nonisolated static func optionSpokenLabel(name: String, replacement: LiveExercise) -> String {
        String(localized: "\(name), \(proposalSpokenText(replacement))", bundle: .module)
    }
}

/// One alternative: its figure (or the symbol of its movement), its name, the proposed load and a chevron.
private struct ReplacementRow: View {
    let info: ExerciseInfo
    let detail: String

    var body: some View {
        ObsidianCard {
            HStack(spacing: 14) {
                ExerciseIllustrationChip(illustration: info.illustration, equipment: info.equipment,
                                         fallbackSystemName: info.pattern.symbolName)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.name)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}
