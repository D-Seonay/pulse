import PulseDesignSystem
import PulseServices
import SwiftUI

/// The « Saisir une séance passée » form (spec M4 §19.4): date, start time, duration, routine or empty session. To
/// present in a `NavigationStack`: it provides « Annuler » and « Saisir les séries », hands the session to enter to `onStart`,
/// then closes. When edited, it asks for confirmation before being closed without entering, and a swipe no longer closes it.
public struct PastSessionForm: View {
    private let model: TrainModel
    private let onStart: (SessionLaunch) -> Void
    /// Kept like `draft`: a view recreated later (the round hour has changed) must not think the form was edited.
    @State private var initialDraft: PastSessionDraft
    @State private var draft: PastSessionDraft
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var dismiss

    public init(model: TrainModel, onStart: @escaping (SessionLaunch) -> Void) {
        self.model = model
        self.onStart = onStart
        let initial = model.initialPastDraft()
        _initialDraft = State(initialValue: initial)
        _draft = State(initialValue: initial)
    }

    private var hasChanges: Bool {
        draft != initialDraft
    }

    public var body: some View {
        let problem = model.pastProblem(draft)
        Form {
            Section(String(localized: "Quand", bundle: .module)) {
                DatePicker(String(localized: "Date", bundle: .module), selection: $draft.day, in: ...model.now,
                           displayedComponents: .date)
                    .frame(minHeight: 44)
                DatePicker(String(localized: "Début", bundle: .module), selection: $draft.startTime,
                           displayedComponents: .hourAndMinute)
                    .frame(minHeight: 44)
                Stepper(value: $draft.durationMinutes, in: PastSessionDraft.durationRange, step: PastSessionDraft.durationStep) {
                    Text(String(localized: "Durée : \(PulseFormat.duration(minutes: draft.durationMinutes))", bundle: .module))
                }
                .accessibilityLabel(String(localized: "Durée", bundle: .module))
                .accessibilityValue(PulseSpoken.duration(seconds: draft.durationMinutes * 60))
                .frame(minHeight: 44)
            }
            .listRowBackground(PulsePalette.surface)
            Section {
                Picker(String(localized: "Séance", bundle: .module), selection: $draft.routineID) {
                    Text(String(localized: "Séance vide", bundle: .module)).tag(UUID?.none)
                    ForEach(model.routines.filter { $0.day.kind == .strength }) { routine in
                        Text(routine.day.name).tag(UUID?.some(routine.day.id))
                    }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
            } footer: {
                Text(String(localized: """
                    Les charges proposées viennent de tes séances d'avant cette date. Pas de chrono ni de notification : tu \
                    coches ce que tu as fait.
                    """, bundle: .module))
            }
            .listRowBackground(PulsePalette.surface)
            if let problem {
                Section {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .pulseAnnounceError(problem)
        .navigationTitle(String(localized: "Séance passée", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module), action: cancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Saisir les séries", bundle: .module), action: start)
                    .disabled(problem != nil)
                    .accessibilityIdentifier(TrainIdentifiers.pastSessionStart)
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
    }

    private func cancel() {
        if hasChanges {
            confirmsDiscard = true
        } else {
            dismiss()
        }
    }

    private func start() {
        guard let launch = model.pastLaunch(draft) else { return }
        onStart(launch)
        dismiss()
    }
}

#if DEBUG
/// Sets up the preview tab (PPL program), then opens the form on its routines.
private struct PastSessionFormPreview: View {
    @State private var model: TrainModel?

    var body: some View {
        NavigationStack {
            if let model {
                PastSessionForm(model: model) { _ in }
            } else {
                ProgressView()
            }
        }
        .task {
            let model = await TrainPreviewSupport.model(now: TrainPreviewSupport.date(day: 2, hour: 9))
            await model.refresh()
            self.model = model
        }
    }
}

#Preview("Séance passée") {
    PastSessionFormPreview()
}

#Preview("Séance passée, accessibilité XL") {
    PastSessionFormPreview()
        .dynamicTypeSize(.accessibility3)
}
#endif
