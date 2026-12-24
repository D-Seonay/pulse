import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A supplement's form (spec M5 §10, mockup `supplement-new`): suggestions, name, dosage form, dose (fixed or weight-based,
/// #182), timing, days, reminder, Apple Health, stock. To present in a `NavigationStack`: it provides « Annuler » and
/// « Enregistrer ». A modified draft is not lost by a swipe or by « Annuler » without confirmation; a failed save shows in
/// the form.
struct SupplementFormView: View {
    let model: SupplementsModel
    let editing: Supplement?
    /// The draft at opening: the form is modified as soon as `draft` differs from it.
    @State private var initialDraft: SupplementDraft
    @State private var draft: SupplementDraft
    @State private var archiving: Supplement?
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(model: SupplementsModel, editing: Supplement?) {
        self.model = model
        self.editing = editing
        let initial = model.draft(for: editing)
        _initialDraft = State(initialValue: initial)
        _draft = State(initialValue: initial)
    }

    private var isDirty: Bool { draft != initialDraft }

    var body: some View {
        Form {
            if editing == nil { suggestions }
            identity
            SupplementDoseSection(draft: $draft, model: model)
            moment
            Section {
                Toggle(String(localized: "Rappel", bundle: .module), isOn: $draft.reminder)
                    .frame(minHeight: 44)
            } footer: {
                Text(String(localized: "Une notification avec un bouton « Pris », même écran verrouillé.", bundle: .module))
            }
            .listRowBackground(PulsePalette.surface)
            health
            stock
            if let editing { archiveSection(editing) }
            // Messages read as section notes, not as a short card of their own between the full-height rows.
            if let problem = model.problem(of: draft), draft != SupplementDraft() {
                Section {
                } footer: {
                    Text(problem).foregroundStyle(PulsePalette.bad)
                }
            }
            if let message = model.editorError {
                Section {
                } footer: {
                    Text(message)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
            } footer: {
                Text(SupplementLabels.disclaimer)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(editing == nil ? String(localized: "Nouveau complément", bundle: .module) : draft.name)
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module)) {
                    if isDirty { confirmsDiscard = true } else { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) {
                    Task { _ = await model.save(draft, editing: editing) }
                }
                .disabled(model.problem(of: draft) != nil || model.isSaving)
                .accessibilityIdentifier(SupplementsIdentifiers.formSave)
            }
        }
        .interactiveDismissDisabled(isDirty)
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
        .supplementArchiveConfirmation($archiving) { supplement in
            Task { await model.archive(supplement) }
        }
    }

    // MARK: Sections

    private var suggestions: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SupplementCatalog.suggestions) { suggestion in
                        Button(suggestion.name) { draft.apply(suggestion) }
                            .buttonStyle(PillButtonStyle(prominent: draft.suggestionID == suggestion.id))
                            .accessibilityAddTraits(draft.suggestionID == suggestion.id ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text(String(localized: "Suggestions", bundle: .module))
        } footer: {
            Text(String(localized: "Une suggestion remplit tout sauf la dose : c'est la tienne.", bundle: .module))
        }
        .listRowBackground(Color.clear)
    }

    private var identity: some View {
        Section {
            TextField(String(localized: "Nom", bundle: .module), text: $draft.name)
                .frame(minHeight: 44)
                .accessibilityIdentifier(SupplementsIdentifiers.formName)
            Picker(String(localized: "Forme", bundle: .module), selection: $draft.form) {
                ForEach(SupplementForm.allCases, id: \.self) { Text(SupplementLabels.form($0)).tag($0) }
            }
            .frame(minHeight: 44)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var moment: some View {
        Section(String(localized: "Moment", bundle: .module)) {
            ForEach(SupplementTiming.allCases, id: \.self) { timing in
                Button { draft.setTiming(timing) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: SupplementLabels.timingIcon(timing))
                            .frame(width: 24)
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SupplementText.timing(timing)).foregroundStyle(PulsePalette.text)
                            Text(SupplementLabels.timingDetail(timing)).font(.footnote).foregroundStyle(PulsePalette.text2)
                        }
                        Spacer()
                        if draft.timing == timing {
                            Image(systemName: "checkmark").foregroundStyle(PulsePalette.text)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(draft.timing == timing ? .isSelected : [])
            }
            if draft.timing == .bedtime {
                followNights
            }
            if draft.showsTimePicker(habitualBedtime: model.overview.habitualBedtimeMinutes) {
                DatePicker(String(localized: "Heure", bundle: .module), selection: timeBinding, displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
            }
            Picker(String(localized: "Jours", bundle: .module), selection: $draft.days) {
                ForEach(SupplementDays.allCases, id: \.self) { Text(SupplementLabels.days($0)).tag($0) }
            }
            .frame(minHeight: 44)
            if draft.days == .custom {
                WeekdayToggleRow(selection: $draft.weekdays)
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// « Suivre mes nuits », and the time it gives or why the fixed time applies.
    private var followNights: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(String(localized: "Suivre mes nuits", bundle: .module), isOn: $draft.followsNights)
                .frame(minHeight: 44)
            if draft.followsNights {
                Text(model.followNightsNote)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var health: some View {
        Section {
            Picker(String(localized: "Écrire dans Apple Santé", bundle: .module), selection: $draft.healthType) {
                Text(SupplementLabels.healthType(nil)).tag(SupplementHealthType?.none)
                ForEach(SupplementHealthType.allCases, id: \.self) { type in
                    Text(SupplementLabels.healthType(type)).tag(SupplementHealthType?.some(type))
                }
            }
            .frame(minHeight: 44)
        } footer: {
            Text(draft.healthNote(weightKg: model.weightKg) ?? String(localized: """
                Apple Santé a un type pour la vitamine D, le magnésium, la caféine et les protéines. Les autres restent dans Pulse.
                """, bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var stock: some View {
        Section {
            numberRow(String(localized: "Doses restantes", bundle: .module), value: $draft.stock)
            if draft.stock != nil {
                numberRow(String(localized: "Prévenir sous", bundle: .module), value: $draft.threshold)
            }
        } header: {
            Text(String(localized: "Stock", bundle: .module))
        } footer: {
            Text(String(localized: "En prises : chaque prise retire 1. Laisse vide pour ne pas suivre le stock.", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// The form's shared rows and bindings, outside the type body so that it stays short.
extension SupplementFormView {
    /// The title is the field name for VoiceOver; « — » is only the visual hint of an empty field.
    private func numberRow(_ title: String, value: Binding<Double?>) -> some View {
        let field = TextField(title, value: value, format: .number.locale(PulseLocale.current),
                              prompt: Text(String(localized: "—", bundle: .module)))
            .pulseNumericKeyboard()
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).accessibilityHidden(true)
                    field
                }
            } else {
                HStack {
                    Text(title).accessibilityHidden(true)
                    Spacer()
                    field.multilineTextAlignment(.trailing).frame(maxWidth: 100)
                }
            }
        }
        .frame(minHeight: 44)
    }

    private func archiveSection(_ supplement: Supplement) -> some View {
        Section {
            // The palette's signal rather than system red, too light on paper (3.4:1): like « Tout supprimer ».
            Button(role: .destructive) {
                archiving = supplement
            } label: {
                Text(String(localized: "Archiver", bundle: .module))
                    .foregroundStyle(PulsePalette.bad)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// The form's time as a `Date` for the picker, the day does not matter.
    private var timeBinding: Binding<Date> {
        let calendar = model.environment.calendar
        let day = calendar.startOfDay(for: model.environment.now())
        return Binding(
            get: { calendar.date(byAdding: .minute, value: draft.minutes, to: day) ?? day },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                draft.minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            })
    }
}
