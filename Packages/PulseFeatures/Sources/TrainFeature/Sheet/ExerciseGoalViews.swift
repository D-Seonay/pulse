import PulseDesignSystem
import PulseDomain
import SwiftUI

/// L'objectif à long terme de l'exercice (issue #150) : la performance visée, puis « Atteint le … » avec 🎯, le mois estimé
/// (« Vers mars 2027 ») ou « Plus d'un an au rythme actuel ». « Fixer » ou « Modifier » ouvre la saisie.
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
                    Button(model.longTermGoal == nil ? String(localized: "Fixer", bundle: .module)
                                                     : String(localized: "Modifier", bundle: .module)) { isEditing = true }
                        .frame(minHeight: PulseMetrics.minTapTarget)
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

/// La saisie de l'objectif à long terme : la charge dans l'unité de l'utilisateur et 1 à 12 répétitions. « Retirer l'objectif »
/// efface un objectif existant, après confirmation.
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

    /// « Retirer l'objectif », après confirmation (issue #330) : l'objectif et la date où il a été atteint sont effacés.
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
        // Une charge relue telle quelle garde sa valeur stockée : 100 kg relus « 220,5 » lb ne deviennent pas 100,02 kg.
        let kilograms = TrainUnits.storedWeight(displayed: weight, previous: model.longTermGoal?.weightKg, units: .current)
            ?? PulseUnits.current.kilograms(displayed: weight)
        Task {
            await model.setLongTermGoal(weightKg: kilograms, reps: reps)
            dismiss()
        }
    }
}

/// Les réglages de séance de l'exercice (issue #153) : évaluer l'effort (RPE) et la progression proposée, actifs par défaut.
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
