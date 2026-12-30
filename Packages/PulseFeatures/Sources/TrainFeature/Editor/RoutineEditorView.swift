import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The editor of a routine (spec M4 §11.2): its name, the estimated duration, then its exercises, reorderable, each with its
/// settings. Changes form a draft, saved by « Enregistrer » and discarded, after confirmation, on exit. A mixed day shows its
/// steps read-only: only its name can be changed.
/// To present in a navigation stack: the screen provides « Annuler » and « Enregistrer » itself and closes itself.
public struct RoutineEditorView: View {
    @State private var model: RoutineEditorModel
    @State private var expanded: UUID?
    @State private var isReordering = false
    @State private var isPicking = false
    @State private var confirmsDiscard = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// True when the preview wants the first exercise expanded on open.
    private var expandsFirstExercise = false
    @Environment(\.dismiss) private var dismiss

    #if DEBUG
    /// The same view, with its first exercise expanded: for previews.
    func expandingFirstExercise(_ expands: Bool) -> RoutineEditorView {
        var copy = self
        copy.expandsFirstExercise = expands
        return copy
    }
    #endif

    /// The model is kept by the screen: the first one received wins, as `@State` does.
    public init(model: RoutineEditorModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        Group {
            if model.isMissing {
                Text(String(localized: "Cette routine est introuvable ou ne peut pas être modifiée ici.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .padding(PulseMetrics.spacing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if model.hasLoaded {
                list
            } else if let message = model.errorMessage {
                loadFailure(message)
            } else {
                ProgressView()
                    .accessibilityLabel(String(localized: "Chargement de la routine", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(PulsePalette.background)
        .navigationTitle(model.day.name.isEmpty ? String(localized: "Routine", bundle: .module) : model.day.name)
        .pulseInlineTitle()
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module), action: cancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) { Task { await save() } }
                    .disabled(!model.canSave || isSaving)
                    .accessibilityIdentifier(TrainIdentifiers.routineSave)
            }
        }
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
        .sheet(isPresented: $isPicking) {
            NavigationStack {
                LibraryView(model: model.libraryModel(), onPick: pick)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(String(localized: "Annuler", bundle: .module)) { isPicking = false }
                        }
                    }
            }
        }
        .pulseAnnounceError(errorMessage ?? model.errorMessage)
        .task {
            await model.load()
            if expandsFirstExercise { expanded = model.day.exercises.first?.id }
        }
    }

    /// The read failed: the message and a way to retry, rather than an endless indicator.
    private func loadFailure(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.bad)
                .multilineTextAlignment(.center)
            Button(String(localized: "Réessayer", bundle: .module)) { Task { await model.load() } }
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(PulseMetrics.spacing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        List {
            Section {
                TextField(String(localized: "Nom de la routine", bundle: .module),
                          text: Binding(get: { model.day.name }, set: { model.rename($0) }))
                    .frame(minHeight: 44)
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityLabel(spokenSummary)
            }
            .listRowBackground(PulsePalette.surface)
            if model.isMixed {
                RoutineMixedStepsSection(model: model)
            } else {
                exercisesSection
            }
            if let message = errorMessage ?? model.errorMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .reordering(isReordering)
    }

    /// The exercises, reorderable, each with its settings; not shown for a mixed day, whose steps are read-only.
    private var exercisesSection: some View {
        Section {
            ForEach(Array(model.day.exercises.enumerated()), id: \.element.id) { index, exercise in
                RoutineExerciseEditor(model: model, index: index, isExpanded: expanded == exercise.id && !isReordering) {
                    expanded = expanded == exercise.id ? nil : exercise.id
                }
                .accessibilityAction(named: String(localized: "Monter", bundle: .module)) { move(index, by: -1) }
                .accessibilityAction(named: String(localized: "Descendre", bundle: .module)) { move(index, by: 1) }
            }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
            addButton
        } header: {
            header
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var header: some View {
        HStack {
            Text(String(localized: "Exercices", bundle: .module))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if model.day.exercises.count > 1 {
                Button { isReordering.toggle() } label: {
                    Text(isReordering ? String(localized: "OK", bundle: .module) : String(localized: "Réordonner", bundle: .module))
                        .frame(minHeight: PulseMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .textCase(nil)
                .accessibilityLabel(isReordering ? String(localized: "Terminer le réordonnancement", bundle: .module)
                                        : String(localized: "Réordonner les exercices", bundle: .module))
            }
        }
    }

    private var addButton: some View {
        Button { isPicking = true } label: {
            Label(String(localized: "Ajouter des exercices", bundle: .module), systemImage: "plus")
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier(TrainIdentifiers.routineAddExercises)
    }

    /// « 5 exercices · ~ 55 min »; « 16 étapes · ~ 80 min » for a mixed day.
    private var summary: String {
        model.isMixed ? TrainText.mixedEditorSummary(stepCount: model.mixedSteps.count, estimatedMinutes: model.estimatedMinutes)
            : TrainText.editorSummary(exerciseCount: model.day.exercises.count, estimatedMinutes: model.estimatedMinutes)
    }

    /// « 5 exercices, environ 55 minutes »; « 16 étapes, environ 1 heure 20 minutes » for a mixed day.
    private var spokenSummary: String {
        model.isMixed
            ? TrainText.mixedEditorSummarySpoken(stepCount: model.mixedSteps.count, estimatedMinutes: model.estimatedMinutes)
            : TrainText.editorSummarySpoken(exerciseCount: model.day.exercises.count, estimatedMinutes: model.estimatedMinutes)
    }

    // MARK: - Actions

    private func cancel() {
        if model.hasChanges {
            confirmsDiscard = true
        } else {
            dismiss()
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await model.save()
            dismiss()
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer la routine.", bundle: .module)
        }
    }

    /// Adds the chosen exercises after reloading the user's ones, in case one was just created.
    private func pick(_ references: [ExerciseReference]) {
        isPicking = false
        Task {
            try? await model.refreshReferences()
            model.add(references)
        }
    }

    /// Moves the exercise by one step, for VoiceOver.
    private func move(_ index: Int, by offset: Int) {
        let target = index + offset
        guard model.day.exercises.indices.contains(target) else { return }
        model.move(fromOffsets: IndexSet(integer: index), toOffset: offset > 0 ? target + 1 : target)
    }
}

private extension View {
    /// The « Réordonner » mode: the drag handles appear on iOS; on Mac, rows move without a mode.
    func reordering(_ isActive: Bool) -> some View {
        #if os(iOS)
        environment(\.editMode, .constant(isActive ? .active : .inactive))
        #else
        self
        #endif
    }
}
