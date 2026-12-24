import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Screen 3, `profil-init`: first name, build, units and lifting experience. Nothing is required; « Continuer » is blocked
/// only by a height or weight out of bounds (same bounds as Settings and weigh-ins), whose message shows under the field.
struct ProfileStepView: View {
    /// The numeric fields: the decimal keyboard has no Return key, « OK » closes it.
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
                    // Two menus (feet, inches) do not fit in half a width: the height takes its own line.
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
                // While typing, the corrected value is not written yet: the button stays active, the model decides.
                .disabled(focusedField == nil && !model.canContinueFromProfile)
        }
    }

    /// A numeric field being typed only commits its value when it loses focus: we remove focus first, and let the form write it
    /// into the profile before saving. An out-of-bounds value written this way stops the model, and its message appears under
    /// the field.
    private func continueFromProfile() async {
        if focusedField != nil {
            focusedField = nil
            try? await Task.sleep(for: .milliseconds(100))
        }
        await model.continueFromProfile()
    }

    // MARK: - Fields

    /// Two fields side by side; one under the other at accessibility sizes, where their values would be cut off.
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

    /// In centimeters, or in feet and inches in a region using the US or British system: two menus, the height stays stored in
    /// centimeters.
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

    /// The bounds of an out-of-range height or weight, under the field (same bounds as Settings and weigh-ins).
    @ViewBuilder
    private func measureError(_ message: String?) -> some View {
        if let message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The input of a measure: the visible unit next to it is hidden, the field says it in its label. The decimal keyboard has
    /// no Return key: « OK », above the keyboard, closes it and commits the value.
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

    /// Lifting experience, optional and the only lifting level question: the level (and the proposed increments) is derived
    /// from it, and it makes the projected 1RM trend more accurate.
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

    // MARK: - Bindings

    /// The weight in the draft's unit (the region's); the profile keeps it in kilos.
    private func weightBinding(units: PulseUnits) -> Binding<Double?> {
        Binding(get: { OnboardingCopy.displayedBodyWeight(model.profile.weightKg, units: units) },
                set: { model.profile.weightKg = OnboardingCopy.storedBodyWeight($0, units: units) })
    }

    /// An empty first name means no first name.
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

#Preview("Profile, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .profile))
        .dynamicTypeSize(.accessibility3)
}
#endif
