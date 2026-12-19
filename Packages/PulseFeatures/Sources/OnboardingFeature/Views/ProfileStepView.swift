import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Écran 3, `profil-init` : prénom, morphologie, unités et ancienneté en musculation. Rien n'est obligatoire ; « Continuer »
/// n'est bloqué que par une taille ou un poids hors bornes (mêmes bornes que les Paramètres et les pesées), dont le message
/// s'affiche sous le champ.
struct ProfileStepView: View {
    /// Les champs numériques : le clavier décimal n'a pas de touche Retour, « OK » le referme.
    private enum MeasureField: Hashable {
        case height, weight
    }

    @Bindable var model: OnboardingModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focusedField: MeasureField?

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(
                title: String(localized: "Quelques repères sur toi", bundle: .module),
                subtitle: String(
                    localized: "Ils servent aux zones cardiaques et aux estimations de charge, rien d'autre.", bundle: .module))
            VStack(spacing: 14) {
                nameField
                sexField
                birthDateField
                if model.units.heightUnit == .feetAndInches {
                    // Deux menus (pieds, pouces) ne tiennent pas dans une demi-largeur : la taille prend sa ligne.
                    heightField
                    weightField
                } else {
                    pair {
                        heightField
                    } second: {
                        weightField
                    }
                }
                trainingAgeField
            }
        } footer: {
            OnboardingButton(
                title: String(localized: "Continuer", bundle: .module), identifier: OnboardingIdentifiers.profileContinue,
                style: PrimaryButtonStyle()
            ) { await continueFromProfile() }
                // Pendant la saisie, la valeur corrigée n'est pas encore écrite : le bouton reste actif, le modèle tranche.
                .disabled(focusedField == nil && !model.canContinueFromProfile)
        }
    }

    /// Un champ numérique en cours de saisie ne valide sa valeur qu'en perdant le focus : on le lui retire d'abord, et on laisse
    /// le formulaire l'écrire dans le profil avant d'enregistrer. Une valeur hors bornes ainsi écrite arrête le modèle, et son
    /// message apparaît sous le champ.
    private func continueFromProfile() async {
        if focusedField != nil {
            focusedField = nil
            try? await Task.sleep(for: .milliseconds(100))
        }
        await model.continueFromProfile()
    }

    // MARK: - Champs

    /// Deux champs côte à côte ; l'un sous l'autre aux tailles d'accessibilité, où leurs valeurs se couperaient.
    private func pair<First: View, Second: View>(
        @ViewBuilder _ first: () -> First, @ViewBuilder second: () -> Second
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            first()
            second()
        }
    }

    private var nameField: some View {
        OnboardingField(title: String(localized: "Prénom affiché", bundle: .module)) {
            TextField(
                String(localized: "Prénom affiché", bundle: .module), text: firstNameBinding,
                prompt: Text(String(localized: "Facultatif", bundle: .module)))
                .pulseGivenNameField()
                .onboardingInput()
        }
    }

    private var sexField: some View {
        OnboardingField(title: String(localized: "Sexe", bundle: .module)) {
            Picker(String(localized: "Sexe", bundle: .module), selection: $model.profile.sex) {
                Text(String(localized: "Femme", bundle: .module)).tag(Sex.female)
                Text(String(localized: "Homme", bundle: .module)).tag(Sex.male)
                Text(String(localized: "Non précisé", bundle: .module)).tag(Sex.unspecified)
            }
            .adaptiveSegmentedPicker()
            .labelsHidden()
        }
    }

    private var birthDateField: some View {
        OnboardingField(title: String(localized: "Date de naissance", bundle: .module)) {
            Group {
                if model.profile.birthDate == nil {
                    Button {
                        model.profile.birthDate = model.suggestedBirthDate
                    } label: {
                        Text(String(localized: "Renseigner", bundle: .module))
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityLabel(String(localized: "Renseigner la date de naissance", bundle: .module))
                } else {
                    DatePicker(
                        String(localized: "Date de naissance", bundle: .module), selection: birthDateBinding,
                        in: ...model.latestBirthDate, displayedComponents: .date)
                        .labelsHidden()
                }
            }
            .onboardingInput()
        }
    }

    /// En centimètres, ou en pieds et pouces dans une région au système américain ou britannique : deux menus, la taille reste
    /// stockée en centimètres.
    private var heightField: some View {
        let title = String(localized: "Taille", bundle: .module)
        return OnboardingField(title: title) {
            if model.units.heightUnit == .feetAndInches {
                ImperialHeightPicker(title: title, centimeters: model.profile.heightCm) { model.profile.heightCm = $0 }
                    .onboardingInput()
            } else {
                measureInput(
                    title: title, value: $model.profile.heightCm,
                    unit: String(localized: "cm", bundle: .module), spokenUnit: .centimeters, field: .height)
            }
            measureError(model.heightError)
        }
        .pulseAnnounceError(model.heightError)
    }

    private var weightField: some View {
        OnboardingField(title: String(localized: "Poids actuel", bundle: .module)) {
            let units = model.units
            measureInput(
                title: String(localized: "Poids actuel", bundle: .module), value: weightBinding(units: units),
                unit: units.weightSymbol, spokenUnit: OnboardingCopy.MeasureUnit(weightIn: units), field: .weight)
            measureError(model.weightError)
        }
        .pulseAnnounceError(model.weightError)
    }

    /// Les bornes d'une taille ou d'un poids hors limites, sous le champ (mêmes bornes que les Paramètres et les pesées).
    @ViewBuilder
    private func measureError(_ message: String?) -> some View {
        if let message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// La saisie d'une mesure : l'unité visible à côté est masquée, le champ la dit dans son étiquette. Le clavier décimal n'a pas
    /// de touche Retour : « OK », au-dessus du clavier, le referme et valide la valeur.
    private func measureInput(
        title: String, value: Binding<Double?>, unit: String, spokenUnit: OnboardingCopy.MeasureUnit, field: MeasureField
    ) -> some View {
        HStack(spacing: 6) {
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)))
                .pulseNumericKeyboard()
                .focused($focusedField, equals: field)
                .toolbar {
                    #if os(iOS)
                    ToolbarItemGroup(placement: .keyboard) {
                        if focusedField == field {
                            Spacer()
                            Button(String(localized: "OK", bundle: .module)) { focusedField = nil }
                        }
                    }
                    #endif
                }
                .accessibilityLabel(OnboardingCopy.measureLabel(title: title, unit: spokenUnit))
            Text(unit)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.muted)
                .accessibilityHidden(true)
        }
        .onboardingInput()
    }

    /// L'ancienneté en musculation, facultative et seule question de niveau en musculation : le niveau (et les incréments
    /// proposés) s'en déduit, et elle rend la tendance projetée du 1RM plus juste.
    private var trainingAgeField: some View {
        let title = String(localized: "Depuis quand fais-tu de la musculation ?", bundle: .module)
        return OnboardingField(title: title) {
            VStack(alignment: .leading, spacing: 8) {
                ChoicePills(
                    options: TrainingAge.allCases.map { (value: $0, label: $0.localizedName) },
                    selection: Binding(get: { model.profile.trainingAge }, set: { model.setTrainingAge($0) }),
                    groupLabel: title)
                Text(String(localized: "Facultatif. Sert à projeter ta progression de force ; modifiable dans les Paramètres.",
                            bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Liens

    /// Le poids dans l'unité du brouillon (celle de la région) ; le profil le garde en kilos.
    private func weightBinding(units: PulseUnits) -> Binding<Double?> {
        Binding(get: { OnboardingCopy.displayedBodyWeight(model.profile.weightKg, units: units) },
                set: { model.profile.weightKg = OnboardingCopy.storedBodyWeight($0, units: units) })
    }

    /// Un prénom vide est l'absence de prénom.
    private var firstNameBinding: Binding<String> {
        Binding(
            get: { model.profile.firstName ?? "" },
            set: { model.profile.firstName = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        )
    }

    private var birthDateBinding: Binding<Date> {
        Binding(
            get: { model.profile.birthDate ?? model.suggestedBirthDate },
            set: { model.profile.birthDate = $0 }
        )
    }
}

#if DEBUG
#Preview {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .profile))
}

#Preview("Profil, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .profile))
        .dynamicTypeSize(.accessibility3)
}
#endif
