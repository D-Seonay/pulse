import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The exercise's long-term goal (issue #150): the target performance, then « Atteint le … » with 🎯, the estimated month
/// (« Vers mars 2027 ») or « Plus d'un an au rythme actuel ». « Fixer » or « Modifier » opens the entry sheet.
struct LongTermGoalCard: View {
    let model: ExerciseSheetModel
    @State private var isEditing = false

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(localized: "Objectif à long terme", bundle: .module))
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button { isEditing = true } label: {
                        Text(model.longTermGoal == nil ? String(localized: "Fixer", bundle: .module)
                                                       : String(localized: "Modifier", bundle: .module))
                            // Inside the label: a frame around the button does not take taps.
                            .frame(minHeight: PulseMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(model.longTermGoal == nil
                                        ? String(localized: "Fixer un objectif à long terme", bundle: .module)
                                        : String(localized: "Modifier l'objectif à long terme", bundle: .module))
                }
                if let goal = model.goalText {
                    goalLine(goal)
                } else {
                    let example = TrainUnits.goalExample(units: .current)
                    Text(String(localized: "Une performance visée, par exemple \(example) : Pulse estime le mois où tu l'atteindras.",
                                bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            LongTermGoalSheet(model: model)
                .presentationDetents([.medium, .large])
        }
    }

    private func goalLine(_ goal: String) -> some View {
        let isReached = if case .reached = model.goalStatus { true } else { false }
        let status = model.goalStatusText ?? ""
        return VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
            Text(verbatim: isReached ? "🎯 \(goal)" : goal)
                .font(PulseFont.value(.title3))
                .foregroundStyle(PulsePalette.text)
            if let status = model.goalStatusText {
                Text(status)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isReached ? PulsePalette.ok : PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Objectif : \(goal). \(status)", bundle: .module))
    }
}

/// Entry of the long-term goal: the load in the user's unit and 1 to 12 reps. « Retirer l'objectif » clears an existing
/// goal, after confirmation.
private struct LongTermGoalSheet: View {
    let model: ExerciseSheetModel
    @State private var weight: Double?
    @State private var reps = 5
    @FocusState private var isWeightFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(String(localized: "Charge", bundle: .module))
                        Spacer(minLength: 12)
                        TextField(String(localized: "Charge", bundle: .module), value: $weight,
                                  format: TrainUnits.weightFormat(units: .current))
                            .multilineTextAlignment(.trailing)
                            .pulseNumericKeyboard()
                            .focused($isWeightFocused)
                            .accessibilityLabel(String(localized: "Charge, en \(PulseUnits.current.weightSymbol)", bundle: .module))
                        Text(PulseUnits.current.weightSymbol)
                            .foregroundStyle(PulsePalette.muted)
                            .accessibilityHidden(true)
                    }
                    Stepper(value: $reps, in: LongTermGoal.repsRange) {
                        Text(String(localized: "\(reps) répétitions", bundle: .module))
                    }
                    .accessibilityValue(String(localized: "\(reps) répétitions", bundle: .module))
                } footer: {
                    Text(String(localized: "Convertie en 1RM estimé (Brzycki), elle se compare à la tendance projetée.",
                                bundle: .module))
                }
                if let goal = model.goalText {
                    removeSection(goal)
                }
            }
            .navigationTitle(String(localized: "Objectif à long terme", bundle: .module))
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer", bundle: .module)) { save() }
                        .disabled((weight ?? 0) <= 0)
                }
            }
        }
        .onAppear {
            if let goal = model.longTermGoal {
                weight = TrainUnits.displayedWeight(goal.weightKg, units: .current)
                reps = goal.reps
            }
        }
    }

    /// « Retirer l'objectif », after confirmation (issue #330): the goal and the date it was reached are cleared.
    private func removeSection(_ goal: String) -> some View {
        Section {
            ConfirmedRemoveButton(String(localized: "Retirer l'objectif", bundle: .module),
                                  question: String(localized: "Retirer l'objectif ?", bundle: .module),
                                  message: TrainText.goalRemovalMessage(goal)) {
                Task {
                    await model.clearLongTermGoal()
                    dismiss()
                }
            }
        }
    }

    private func save() {
        guard let weight, weight > 0 else { return }
        // A load read back as is keeps its stored value: 100 kg read back as « 220,5 » lb do not become 100.02 kg.
        let kilograms = TrainUnits.storedWeight(displayed: weight, previous: model.longTermGoal?.weightKg, units: .current)
            ?? PulseUnits.current.kilograms(displayed: weight)
        Task {
            await model.setLongTermGoal(weightKg: kilograms, reps: reps)
            dismiss()
        }
    }
}

/// The exercise's session settings (issue #153): rating the effort (RPE) and the suggested progression, on by default.
struct ExerciseOptionsCard: View {
    let model: ExerciseSheetModel

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                toggle(String(localized: "Évaluer l'effort (RPE)", bundle: .module),
                       detail: String(localized: "Coupé : la séance ne demande pas le RPE de cet exercice et la progression l'ignore.",
                                      bundle: .module),
                       isOn: Binding(get: { model.rpeEnabled }, set: { value in Task { await model.setRPEEnabled(value) } }))
                if model.info?.pattern.isCardio != true {
                    Divider().overlay(PulsePalette.line)
                    toggle(String(localized: "Progression proposée", bundle: .module),
                           detail: String(localized: """
                               Coupée : aucune hausse n'est proposée, les séries reprennent la dernière fois. Records et historique \
                               ne changent pas.
                               """, bundle: .module),
                           isOn: Binding(get: { model.progressionEnabled },
                                         set: { value in Task { await model.setProgressionEnabled(value) } }))
                }
            }
        }
    }

    private func toggle(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: PulseMetrics.minTapTarget)
    }
}
