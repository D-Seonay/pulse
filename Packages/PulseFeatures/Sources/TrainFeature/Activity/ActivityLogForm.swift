import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The « Noter une activité » form: the sport (those done lately first, the rest behind « Toutes les activités »), a name for
/// « Autre activité », the day, the start time, the duration, the felt effort (the sport's default until one is picked) and a
/// note. To present in a `NavigationStack`: it provides « Annuler » and « Enregistrer », then closes. Once edited, it asks
/// for confirmation before closing without saving, and a swipe no longer closes it.
public struct ActivityLogForm: View {
    /// The sports shown before « Toutes les activités ».
    static let shortListCount = 8

    private let model: TrainModel
    private let onSaved: () -> Void
    @State private var initialDraft: ActivityDraft
    @State private var draft: ActivityDraft
    @State private var order: [ActivityType] = ActivityType.pickerOrder(recent: [])
    @State private var showsAll = false
    @State private var rpeWasPicked = false
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `onSaved` runs once the activity is saved, before the form closes.
    public init(model: TrainModel, onSaved: @escaping () -> Void = {}) {
        self.model = model
        self.onSaved = onSaved
        let initial = model.initialActivityDraft()
        _initialDraft = State(initialValue: initial)
        _draft = State(initialValue: initial)
    }

    private var hasChanges: Bool {
        draft != initialDraft
    }

    /// The problem worth showing: none while no sport is chosen, « Enregistrer » is simply disabled.
    private var shownProblem: String? {
        draft.type == nil ? nil : model.activityProblem(draft)
    }

    public var body: some View {
        Form {
            activitySection
            whenSection
            effortSection
            Section(String(localized: "Note", bundle: .module)) {
                TextField(String(localized: "Comment ça s'est passé (facultatif)", bundle: .module), text: $draft.note,
                          axis: .vertical)
                    .lineLimit(2...6)
            }
            .listRowBackground(PulsePalette.surface)
            if let message = shownProblem ?? saveFailedMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .pulseAnnounceError(shownProblem ?? saveFailedMessage)
        .navigationTitle(String(localized: "Noter une activité", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module), action: cancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) { Task { await save() } }
                    .disabled(model.activityProblem(draft) != nil || isSaving)
                    .accessibilityIdentifier(TrainIdentifiers.activitySave)
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
        .task { order = await model.activityPickerOrder() }
    }

    // MARK: - Sections

    private var activitySection: some View {
        Section {
            ChoicePills(options: shownTypes.map { (value: $0, label: $0.localizedName) }, selection: typeSelection,
                        groupLabel: String(localized: "Activité", bundle: .module))
                .padding(.vertical, 4)
            if !showsAll, order.count > Self.shortListCount {
                Button(String(localized: "Toutes les activités", bundle: .module)) { showsAll = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(TrainIdentifiers.activityShowAll)
            }
            if draft.type == .other {
                TextField(String(localized: "Nom de l'activité (facultatif)", bundle: .module), text: $draft.customName)
                    .frame(minHeight: 44)
            }
        } header: {
            Text(String(localized: "Activité", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var whenSection: some View {
        Section(String(localized: "Quand", bundle: .module)) {
            DatePicker(String(localized: "Date", bundle: .module), selection: $draft.day, in: ...model.now, displayedComponents: .date)
                .frame(minHeight: 44)
            DatePicker(String(localized: "Début", bundle: .module), selection: $draft.startTime, displayedComponents: .hourAndMinute)
                .frame(minHeight: 44)
            Stepper(value: $draft.durationMinutes, in: ActivityDraft.durationRange, step: ActivityDraft.durationStep) {
                Text(String(localized: "Durée : \(PulseFormat.duration(minutes: draft.durationMinutes))", bundle: .module))
            }
            .accessibilityLabel(String(localized: "Durée", bundle: .module))
            .accessibilityValue(PulseSpoken.duration(seconds: draft.durationMinutes * 60))
            .frame(minHeight: 44)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var effortSection: some View {
        Section {
            ScalePills(options: Self.rpeOptions, selection: rpeSelection,
                       groupLabel: String(localized: "Effort ressenti, de 1 à 10", bundle: .module),
                       columns: typeSize.isAccessibilitySize ? 3 : 5)
                .padding(.vertical, 4)
        } header: {
            Text(String(localized: "Effort ressenti", bundle: .module))
        } footer: {
            Text(effortFooter)
        }
        .listRowBackground(PulsePalette.surface)
    }

    // MARK: - Bindings and texts

    /// The sports shown: the short list, the chosen one always among them, or all of them.
    private var shownTypes: [ActivityType] {
        guard !showsAll, order.count > Self.shortListCount else { return order }
        var shown = Array(order.prefix(Self.shortListCount))
        if let type = draft.type, !shown.contains(type) { shown.append(type) }
        return shown
    }

    private var typeSelection: Binding<ActivityType?> {
        Binding(get: { draft.type }, set: { type in
            guard let type else { return }
            draft.choose(type, rpeWasPicked: rpeWasPicked)
        })
    }

    private var rpeSelection: Binding<Int?> {
        Binding(get: { draft.rpe }, set: { value in
            guard let value else { return }
            draft.rpe = value
            rpeWasPicked = true
        })
    }

    static var rpeOptions: [ScalePills<Int>.Option] {
        ActivityDraft.rpeRange.map { value in
            ScalePills.Option(value: value, label: "\(value)", spokenLabel: PulseSpoken.outOf(value, ActivityDraft.rpeRange.upperBound),
                              identifier: TrainIdentifiers.activityRPEPrefix + "\(value)")
        }
    }

    private var effortFooter: String {
        let scale = String(localized: "1 : très facile, 10 : maximal. L'activité compte dans ta charge d'entraînement.", bundle: .module)
        guard let type = draft.type, !rpeWasPicked else { return scale }
        let proposed = String(localized: "\(type.localizedName) : \(ActivityDraft.defaultRPE(of: type)) proposé.", bundle: .module)
        return "\(proposed) \(scale)"
    }

    private var saveFailedMessage: String? {
        saveFailed ? String(localized: "Pulse n'a pas pu enregistrer cette activité.", bundle: .module) : nil
    }

    // MARK: - Actions

    private func cancel() {
        if hasChanges {
            confirmsDiscard = true
        } else {
            dismiss()
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            saveFailed = false
            try await model.logActivity(draft)
            PulseHaptics.success()
            onSaved()
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

#if DEBUG
/// Sets up the preview tab, then opens the form.
private struct ActivityLogFormPreview: View {
    @State private var model: TrainModel?

    var body: some View {
        NavigationStack {
            if let model {
                ActivityLogForm(model: model)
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

#Preview("Log an activity") {
    ActivityLogFormPreview()
}

#Preview("Log an activity, accessibility XL") {
    ActivityLogFormPreview()
        .dynamicTypeSize(.accessibility3)
}
#endif
