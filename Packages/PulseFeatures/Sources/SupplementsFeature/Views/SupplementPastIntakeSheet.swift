import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// « Prise passée », opened from a supplement's detail screen: the day and time of a forgotten intake, from the oldest of the
/// 30 days shown to now. It proposes the last day due and missed, at the planned time. A day that already has an intake
/// says so and cannot be saved. To present in a `NavigationStack`: it provides « Annuler » and « Enregistrer ».
struct SupplementPastIntakeSheet: View {
    let model: SupplementsModel
    let supplement: Supplement
    let history: SupplementHistory?
    @State private var date: Date
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss

    init(model: SupplementsModel, supplement: Supplement, history: SupplementHistory?) {
        self.model = model
        self.supplement = supplement
        self.history = history
        _date = State(initialValue: SupplementsModel.proposedPastIntake(for: supplement, history: history,
                                                                        now: model.environment.now(),
                                                                        calendar: model.environment.calendar))
    }

    private var calendar: Calendar { model.environment.calendar }

    var body: some View {
        let range = SupplementsModel.pastIntakeRange(now: model.environment.now(), calendar: calendar)
        let existing = SupplementsModel.intake(onDayOf: date, in: history, calendar: calendar)
        Form {
            Section {
                DatePicker(String(localized: "Jour et heure", bundle: .module), selection: $date, in: range,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .environment(\.calendar, calendar)
                    .environment(\.timeZone, calendar.timeZone)
                    .tint(PulsePalette.text)
                    .accessibilityIdentifier(SupplementsIdentifiers.pastIntakeDate)
            } footer: {
                Text(footer)
            }
            .listRowBackground(PulsePalette.surface)
            if let existing {
                Section {
                    Text(SupplementsModel.alreadyTakenText(existing, calendar: calendar))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if let message = model.pastIntakeError {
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
        .navigationTitle(String(localized: "Prise passée", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module)) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) { save() }
                    .disabled(existing != nil || isSaving)
                    .accessibilityIdentifier(SupplementsIdentifiers.pastIntakeSave)
            }
        }
        .onAppear { model.pastIntakeError = nil }
    }

    /// « 5 g, une dose retirée du stock. Jusqu'à 30 jours en arrière. »
    private var footer: String {
        let dose = SupplementText.dose(of: supplement)
        if supplement.stockDoses != nil {
            return String(localized: "\(dose), une dose retirée du stock. Jusqu'à 30 jours en arrière.", bundle: .module)
        }
        return String(localized: "\(dose). Jusqu'à 30 jours en arrière.", bundle: .module)
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            if await model.recordPastIntake(supplementID: supplement.id, at: date) { dismiss() }
        }
    }
}
