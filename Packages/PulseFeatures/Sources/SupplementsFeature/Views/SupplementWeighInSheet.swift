import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The weigh-in added from a supplement's form (#182), when Pulse has no weight yet for a weight-based dose: the weight in
/// the app's unit, saved now like a weigh-in on the Weight screen (the profile follows). To present in a `NavigationStack`:
/// it provides « Annuler » and « Enregistrer ». A rejected weight leaves the sheet open with its message.
struct SupplementWeighInSheet: View {
    let model: SupplementsModel
    @State private var weight: Double?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let units = PulseUnits.current
        Form {
            Section {
                HStack(spacing: 8) {
                    TextField(String(localized: "Poids, en \(PulseSpoken.weightUnitName(units: units))", bundle: .module),
                              value: $weight, format: .number.locale(PulseLocale.current),
                              prompt: Text(verbatim: SupplementLabels.weighInPrompt(units: units)))
                        .pulseNumericKeyboard()
                        .focused($isFocused)
                        .font(PulseFont.value(.title2))
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityIdentifier(SupplementsIdentifiers.weighInField)
                    Text(verbatim: units.weightSymbol)
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { isFocused = true }
            } header: {
                Text(String(localized: "Poids en \(PulseSpoken.weightUnitName(units: units))", bundle: .module))
            } footer: {
                Text(String(localized: "Enregistrée maintenant, comme une pesée de l'écran Poids.", bundle: .module))
            }
            .listRowBackground(PulsePalette.surface)
            if let message = model.weighInError {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(String(localized: "Nouvelle pesée", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module)) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) { save(units: units) }
                    .disabled(weight == nil || isSaving)
                    .accessibilityIdentifier(SupplementsIdentifiers.weighInSave)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { isFocused = true }
    }

    private func save(units: PulseUnits) {
        guard let weight, !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            if await model.addWeight(kilograms: units.kilograms(displayed: weight)) { dismiss() }
        }
    }
}
