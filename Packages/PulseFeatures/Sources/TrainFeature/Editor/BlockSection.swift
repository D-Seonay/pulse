import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le bloc du programme actif dans l'éditeur (#247) : « Organiser en bloc » sans bloc ; sinon sa durée, son début et la semaine
/// en cours, qui ouvrent la feuille du bloc au toucher. Une `Section` de liste.
struct BlockSection: View {
    let model: ProgramEditorModel
    let onEdit: () -> Void

    var body: some View {
        Section {
            if let summary = model.blockSummary {
                Button(action: onEdit) {
                    LabeledRow(title: summary, detail: model.blockDetail, systemImage: "square.stack.3d.up")
                }
                .accessibilityHint(String(localized: "Change la durée ou le début du bloc, ou le retire", bundle: .module))
                .accessibilityIdentifier(TrainIdentifiers.programBlock)
            } else {
                Button(action: onEdit) {
                    Label(String(localized: "Organiser en bloc", bundle: .module), systemImage: "square.stack.3d.up")
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier(TrainIdentifiers.programBlock)
            }
        } header: {
            Text(String(localized: "Bloc", bundle: .module))
        } footer: {
            Text(String(localized: """
                De 4 à 8 semaines : accumulation, une semaine d'intensification, puis une semaine de décharge prévue. Une charge trop \
                haute déclenche toujours la décharge anticipée.
                """, bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// La feuille du bloc : la durée (4 à 8 semaines), le lundi de départ (le lundi prochain par défaut), ce que fait chaque semaine,
/// et « Retirer le bloc » quand il existe, qui demande confirmation.
struct BlockEditorSheet: View {
    let model: ProgramEditorModel
    let onSave: (Int, Date) -> Void
    let onRemove: () -> Void
    @State private var weeks: Int
    @State private var start: Date
    @Environment(\.dismiss) private var dismiss

    init(model: ProgramEditorModel, onSave: @escaping (Int, Date) -> Void, onRemove: @escaping () -> Void) {
        self.model = model
        self.onSave = onSave
        self.onRemove = onRemove
        _weeks = State(initialValue: model.program?.block?.weeks ?? ProgramEditorModel.defaultBlockWeeks)
        _start = State(initialValue: model.blockStart ?? model.defaultBlockStart)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $weeks, in: TrainingBlock.weekRange) {
                        Text(BlockText.duration(weeks: weeks))
                            .font(.body.weight(.semibold))
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(TrainIdentifiers.blockWeeks)
                    Picker(String(localized: "Début", bundle: .module), selection: $start) {
                        ForEach(startChoices, id: \.self) { date in
                            Text(model.mondayText(date)).tag(date)
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(TrainIdentifiers.blockStart)
                } footer: {
                    Text(ProgramEditorModel.phasesText(weeks: weeks))
                }
                .listRowBackground(PulsePalette.surface)
                if model.program?.block != nil {
                    removeSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(PulsePalette.background)
            .navigationTitle(String(localized: "Organiser en bloc", bundle: .module))
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer", bundle: .module)) {
                        onSave(weeks, start)
                        dismiss()
                    }
                    .accessibilityIdentifier(TrainIdentifiers.blockSave)
                }
            }
        }
    }

    /// « Retirer le bloc », après confirmation (issue #330) : un bloc commencé ne se relance pas au même lundi.
    private var removeSection: some View {
        Section {
            ConfirmedRemoveButton(String(localized: "Retirer le bloc", bundle: .module),
                                  question: String(localized: "Retirer le bloc ?", bundle: .module),
                                  message: TrainText.blockRemovalMessage(model.blockSummary)) {
                onRemove()
                dismiss()
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier(TrainIdentifiers.blockRemove)
        } footer: {
            Text(String(localized: "Tes séances avancent de nouveau séance par séance, sans semaines de bloc.", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Les lundis proposés, avec le début d'un bloc déjà commencé s'il est plus ancien.
    private var startChoices: [Date] {
        let choices = model.blockStartChoices
        guard let current = model.blockStart, !choices.contains(current) else { return choices }
        return [current] + choices
    }
}
