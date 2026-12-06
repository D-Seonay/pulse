import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La dose du formulaire (spec M5 §10, #182) : la dose fixe, ou « Dose selon mon poids » avec le ratio de l'utilisateur, son
/// unité et l'aperçu du calcul. Pulse ne propose ni dose ni ratio : il multiplie le ratio saisi par le poids. Sans poids connu,
/// l'interrupteur est grisé, dit pourquoi et propose d'ajouter une pesée.
struct SupplementDoseSection: View {
    @Binding var draft: SupplementDraft
    let model: SupplementsModel
    @State private var weighsIn = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Section {
            perKgToggle
            if draft.perKg {
                ratioRow
                computedDose
            } else {
                doseRow
            }
            if model.weightKg == nil { missingWeight }
        } footer: {
            Text(footer)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var footer: String {
        draft.perKg
            ? String(localized: """
                Le ratio vient de la notice du produit ou d'un professionnel de santé. Pulse le multiplie par ton poids (la tendance \
                de tes pesées) et arrondit ; chaque prise garde la dose de son jour.
                """, bundle: .module)
            : String(localized: "Selon ton poids : indique un ratio par kilo, Pulse fait le calcul.", bundle: .module)
    }

    // MARK: Lignes

    private var perKgToggle: some View {
        Toggle(String(localized: "Dose selon mon poids", bundle: .module),
               isOn: Binding(get: { draft.perKg }, set: { draft.setPerKg($0, weightKg: model.weightKg) }))
            // Sans poids, le mode se coupe encore (un complément déjà selon le poids), mais ne s'allume pas.
            .disabled(model.weightKg == nil && !draft.perKg)
            .frame(minHeight: 44)
            .accessibilityIdentifier(SupplementsIdentifiers.formPerKg)
    }

    /// « Dose par prise », le champ et l'unité : trois éléments liés. Le titre est lu par le champ, l'unité est la valeur du sélecteur.
    private var doseRow: some View {
        quantityRow(QuantityRow(title: String(localized: "Dose par prise", bundle: .module),
                                prompt: String(localized: "Dose", bundle: .module), units: DoseUnit.allCases,
                                label: SupplementLabels.unit, spoken: SupplementLabels.unitSpoken,
                                identifier: SupplementsIdentifiers.formDose),
                    value: $draft.dose)
    }

    /// « Ratio par kilo », le champ et l'unité par kilo (g/kg, mg/kg…), sans les doses.
    private var ratioRow: some View {
        quantityRow(QuantityRow(title: String(localized: "Ratio par kilo", bundle: .module),
                                prompt: String(localized: "Ratio", bundle: .module), units: draft.availableUnits,
                                label: SupplementLabels.ratioUnit, spoken: SupplementLabels.ratioUnitSpoken,
                                identifier: SupplementsIdentifiers.formRatio),
                    value: $draft.ratio)
    }

    /// La dose calculée et le calcul (« 75 kg × 0,1 g/kg = 7,5 g ») ; sans poids, la dernière dose calculée, qui reste celle des
    /// prises jusqu'à la prochaine pesée.
    @ViewBuilder private var computedDose: some View {
        if let dose = draft.computedDose(weightKg: model.weightKg), let ratio = draft.ratio, let weightKg = model.weightKg,
           let preview = draft.perKgPreview(weightKg: weightKg) {
            doseResult(SupplementText.dose(dose, unit: draft.unit), caption: preview)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(SupplementLabels.perKgPreviewSpoken(
                    dose: dose, ratio: ratio, unit: draft.unit,
                    weight: PulseUnits.current.weight(SupplementDosePerKg.calculationWeight(weightKg), maxFractionDigits: 1)))
                .accessibilityIdentifier(SupplementsIdentifiers.formPreview)
        } else if model.weightKg == nil, let dose = draft.fallbackDose {
            doseResult(SupplementText.dose(dose, unit: draft.unit),
                       caption: String(localized: "Dernière dose calculée, gardée jusqu'à ta prochaine pesée.", bundle: .module))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(SupplementsIdentifiers.formPreview)
        } else if draft.ratio != nil, let problem = draft.perKgProblem(weightKg: model.weightKg) {
            // Une dose trop petite (avec l'unité à prendre), ou un ratio changé sans poids pour le recalculer.
            Text(problem)
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44, alignment: .leading)
        }
    }

    private func doseResult(_ dose: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(localized: "Dose par prise", bundle: .module))
                Spacer()
                Text(dose)
                    .font(PulseFont.value(.body))
                    .foregroundStyle(PulsePalette.text)
            }
            Text(caption)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 44)
    }

    /// Pourquoi l'interrupteur est grisé, et la pesée à ajouter.
    private var missingWeight: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Pulse n'a pas encore ton poids : la dose selon ton poids a besoin d'une pesée.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if model.canAddWeight {
                Button(String(localized: "Ajouter mon poids", bundle: .module)) { weighsIn = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(SupplementsIdentifiers.formAddWeight)
                    // Sur le bouton : posée sur la section, la feuille s'appliquerait à chacune de ses rangées.
                    .sheet(isPresented: $weighsIn, onDismiss: model.clearWeighInError) {
                        NavigationStack {
                            SupplementWeighInSheet(model: model)
                        }
                    }
            }
        }
        .padding(.vertical, 4)
    }

    /// Une rangée de quantité : son titre, l'invite du champ, les unités proposées, leurs libellés écrits et dits.
    private struct QuantityRow {
        let title: String
        let prompt: String
        let units: [DoseUnit]
        let label: (DoseUnit) -> String
        let spoken: (DoseUnit) -> String
        let identifier: String
    }

    /// Le titre, le champ et le sélecteur d'unité. Le titre est le nom du champ pour VoiceOver ; l'invite visible reste courte,
    /// pour ne pas être coupée dans la rangée.
    private func quantityRow(_ row: QuantityRow, value: Binding<Double?>) -> some View {
        let field = TextField(row.title, value: value, format: .number.locale(PulseLocale.current), prompt: Text(row.prompt))
            .pulseNumericKeyboard()
            .accessibilityIdentifier(row.identifier)
        let unit = Picker(String(localized: "Unité", bundle: .module), selection: $draft.unit) {
            ForEach(row.units, id: \.self) { Text(row.label($0)).tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .accessibilityLabel(String(localized: "Unité", bundle: .module))
        .accessibilityValue(row.spoken(draft.unit))
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(row.title).accessibilityHidden(true)
                    HStack {
                        field.frame(maxWidth: .infinity, alignment: .leading)
                        unit
                    }
                }
            } else {
                HStack {
                    Text(row.title).accessibilityHidden(true)
                    Spacer()
                    field.multilineTextAlignment(.trailing).frame(maxWidth: 100)
                    unit
                }
            }
        }
        .frame(minHeight: 44)
    }
}
