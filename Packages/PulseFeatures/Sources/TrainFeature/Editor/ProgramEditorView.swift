import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The program editor (spec M4 §11.1): its name, the typical week, its routines and runs, then the other programs and the
/// templates to adopt. To present in the stack of the « Séance » tab, which opens the editor of a routine or a run on
/// tap.
public struct ProgramEditorView: View {
    @State private var model: ProgramEditorModel
    @State private var prompt: NamePrompt?
    @State private var promptText = ""
    @State private var removal: RoutineDay?
    @State private var adoption: ProgramTemplateChoice?
    @State private var activation: ProgramChoice?
    @State private var archival: ProgramChoice?
    @State private var isArchiving = false
    @State private var isEditingBlock = false
    @State private var errorMessage: String?

    /// The model is kept by the screen: the first one received wins, as `@State` does.
    public init(model: ProgramEditorModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        List {
            if let message = errorMessage ?? model.errorMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
            // Before the first read, nothing: the empty state then the program sliding in made the screen jump.
            if let program = model.program {
                activeProgram(program)
            } else if model.hasLoaded {
                Section {
                    Text(String(localized: "Aucun programme actif. Adopte un modèle ou crée un programme vide.", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if model.hasLoaded {
                otherPrograms
                templates
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(String(localized: "Mon programme", bundle: .module))
        .pulseInlineTitle()
        .alert(prompt?.title ?? "", isPresented: isPrompting) {
            TextField(prompt?.placeholder ?? "", text: $promptText)
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
            Button(prompt?.confirmation ?? "") { confirm(prompt, text: promptText) }
        }
        .confirmationDialog(removalTitle, isPresented: isRemoving, titleVisibility: .visible, presenting: removal) { routine in
            Button(String(localized: "Supprimer", bundle: .module), role: .destructive) { perform { try await model.remove(routine.id) } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Elle sort aussi de la semaine. Tes anciennes séances la gardent.", bundle: .module))
        }
        .confirmationDialog(adoptionTitle, isPresented: isAdopting, titleVisibility: .visible, presenting: adoption) { choice in
            Button(String(localized: "Adopter", bundle: .module)) { perform { try await model.adopt(choice.id) } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Le modèle devient ton programme actif ; l'actuel reste dans tes programmes.", bundle: .module))
        }
        .confirmationDialog(activationTitle, isPresented: isActivating, titleVisibility: .visible, presenting: activation) { choice in
            Button(String(localized: "Activer", bundle: .module)) { perform { try await model.activate(choice.id) } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Il devient ton programme actif ; l'actuel reste dans tes programmes.", bundle: .module))
        }
        .confirmationDialog(archivalTitle, isPresented: isArchivingOther, titleVisibility: .visible, presenting: archival) { choice in
            Button(String(localized: "Archiver", bundle: .module), role: .destructive) { perform { try await model.archive(choice.id) } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Il ne sera plus proposé, mais tes séances le gardent.", bundle: .module))
        }
        .confirmationDialog(String(localized: "Archiver ce programme ?", bundle: .module), isPresented: $isArchiving,
                            titleVisibility: .visible) {
            Button(String(localized: "Archiver", bundle: .module), role: .destructive) {
                if let id = model.program?.id { perform { try await model.archive(id) } }
            }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "Il ne sera plus actif ni proposé, mais tes séances le gardent.", bundle: .module))
        }
        .sheet(isPresented: $isEditingBlock) {
            BlockEditorSheet(model: model,
                             onSave: { weeks, start in perform { try await model.setBlock(weeks: weeks, start: start) } },
                             onRemove: { perform { try await model.removeBlock() } })
        }
        .pulseAnnounceError(errorMessage ?? model.errorMessage)
        .task { await model.load() }
    }

    // MARK: - Active program

    @ViewBuilder
    private func activeProgram(_ program: Program) -> some View {
        Section {
            Button { ask(.rename, text: program.name) } label: {
                LabeledRow(title: program.name, detail: summary(of: program), systemImage: "pencil")
            }
            .accessibilityLabel(TrainText.rowSpoken(title: program.name, detail: spokenSummary(of: program)))
            .accessibilityHint(String(localized: "Renomme le programme", bundle: .module))
            if let link = model.shareLink {
                ProgramShareRow(name: program.name, link: link) { model.shareTapped() }
            }
        } header: {
            Text(String(localized: "Programme actif", bundle: .module))
        } footer: {
            if let link = model.shareLink {
                Text(TrainText.shareNote(link))
            }
        }
        .listRowBackground(PulsePalette.surface)
        Section {
            WeekAssignmentView(program: program) { dayID, weekday in
                perform { try await model.assign(dayID, to: weekday) }
            }
        } header: {
            Text(String(localized: "Semaine", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
        routines(of: program)
        BlockSection(model: model) { isEditingBlock = true }
        AntiInterferenceSection(disabled: model.disabledRules) { rule, enabled in
            perform { try await model.setRule(rule, enabled: enabled) }
        }
        Section {
            Button(String(localized: "Archiver ce programme", bundle: .module), role: .destructive) { isArchiving = true }
                .frame(minHeight: 44)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private func routines(of program: Program) -> some View {
        ProgramDaysSection(
            program: program, onAddRoutine: { ask(.newRoutine, text: "") },
            onAddRun: { perform { _ = try await model.addRun() } },
            onDuplicate: { day in perform { try await model.duplicate(day.id) } },
            onRemove: { removal = $0 })
    }

    // MARK: - Other programs and templates

    private var otherPrograms: some View {
        Section {
            ForEach(model.otherPrograms) { other in
                Button { activation = ProgramChoice(id: other.id, name: other.name) } label: {
                    LabeledRow(title: other.name, detail: summary(of: other), systemImage: "arrow.triangle.swap")
                }
                .accessibilityLabel(TrainText.rowSpoken(title: other.name, detail: spokenSummary(of: other)))
                .accessibilityHint(String(localized: "Rend ce programme actif", bundle: .module))
                // No full swipe: archiving goes through its confirmation.
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(String(localized: "Archiver", bundle: .module), role: .destructive) {
                        archival = ProgramChoice(id: other.id, name: other.name)
                    }
                }
            }
            Button { ask(.newProgram, text: "") } label: {
                Label(String(localized: "Créer un programme vide", bundle: .module), systemImage: "plus")
            }
            .frame(minHeight: 44)
        } header: {
            Text(String(localized: "Mes programmes", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var templates: some View {
        Section {
            ForEach(model.templates) { template in
                Button { adoption = ProgramTemplateChoice(id: template.id, name: template.name.localized) } label: {
                    LabeledRow(title: template.name.localized, detail: template.summary.localized, systemImage: "square.and.arrow.down")
                }
                .accessibilityHint(String(localized: "Adopte ce modèle comme programme actif", bundle: .module))
            }
        } header: {
            Text(String(localized: "Modèles", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// The actions and dialogs, outside the body of the type so that it stays short.
extension ProgramEditorView {
    // MARK: - Actions

    private func summary(of program: Program) -> String {
        TrainText.programSummary(routineCount: program.days.count, sessionsPerWeek: program.sessionsPerWeek)
    }

    private func spokenSummary(of program: Program) -> String {
        TrainText.programSummarySpoken(routineCount: program.days.count, sessionsPerWeek: program.sessionsPerWeek)
    }

    private func ask(_ kind: NamePrompt, text: String) {
        promptText = text
        prompt = kind
    }

    private func confirm(_ kind: NamePrompt?, text: String) {
        guard let kind else { return }
        perform {
            switch kind {
            case .rename: try await model.rename(text)
            case .newRoutine: _ = try await model.addRoutine(named: routineName(text))
            case .newProgram: try await model.createEmpty(named: text)
            }
        }
    }

    private func routineName(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Nouvelle routine", bundle: .module) : trimmed
    }

    /// Runs a change; if it fails, the screen keeps its state and shows an error.
    private func perform(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
                errorMessage = nil
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu enregistrer cette modification.", bundle: .module)
            }
        }
    }

    // MARK: - Dialogs

    private var isPrompting: Binding<Bool> {
        Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })
    }

    private var isRemoving: Binding<Bool> {
        Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })
    }

    private var isAdopting: Binding<Bool> {
        Binding(get: { adoption != nil }, set: { if !$0 { adoption = nil } })
    }

    private var removalTitle: String {
        let name = removal?.name ?? ""
        return String(localized: "Supprimer « \(name) » ?", bundle: .module)
    }

    private var adoptionTitle: String {
        let name = adoption?.name ?? ""
        return String(localized: "Adopter « \(name) » ?", bundle: .module)
    }

    private var isActivating: Binding<Bool> {
        Binding(get: { activation != nil }, set: { if !$0 { activation = nil } })
    }

    private var isArchivingOther: Binding<Bool> {
        Binding(get: { archival != nil }, set: { if !$0 { archival = nil } })
    }

    private var activationTitle: String {
        let name = activation?.name ?? ""
        return String(localized: "Activer « \(name) » ?", bundle: .module)
    }

    private var archivalTitle: String {
        let name = archival?.name ?? ""
        return String(localized: "Archiver « \(name) » ?", bundle: .module)
    }
}

/// The question asked by the text input dialog for a name.
private enum NamePrompt {
    case rename
    case newRoutine
    case newProgram

    var title: String {
        switch self {
        case .rename: String(localized: "Renommer le programme", bundle: .module)
        case .newRoutine: String(localized: "Nouvelle routine", bundle: .module)
        case .newProgram: String(localized: "Nouveau programme", bundle: .module)
        }
    }

    var placeholder: String {
        switch self {
        case .rename, .newProgram: String(localized: "Nom du programme", bundle: .module)
        case .newRoutine: String(localized: "Nom de la routine (ex. Push)", bundle: .module)
        }
    }

    var confirmation: String {
        switch self {
        case .rename: String(localized: "Renommer", bundle: .module)
        case .newRoutine, .newProgram: String(localized: "Créer", bundle: .module)
        }
    }
}

private struct ProgramTemplateChoice: Identifiable {
    let id: String
    let name: String
}

/// Another program to make active or to archive, for the time of its confirmation.
private struct ProgramChoice {
    let id: UUID
    let name: String
}
