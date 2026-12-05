import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La pesée ajoutée depuis le formulaire d'un complément (#182), quand Pulse n'a pas encore de poids pour une dose selon le poids :
/// le poids dans l'unité de l'app, enregistré maintenant comme une pesée de l'écran Poids (le profil suit). À présenter dans une
/// `NavigationStack` : elle fournit « Annuler » et « Enregistrer ». Un poids refusé laisse la feuille ouverte avec son message.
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
