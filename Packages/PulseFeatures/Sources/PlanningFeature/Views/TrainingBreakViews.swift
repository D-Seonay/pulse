import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The break running today or coming next: its reason, its days, « Modifier » and « Reprendre ». It takes the place of the
/// day's card while the break covers today.
struct TrainingBreakCard: View {
    let model: PlanningModel
    let pause: TrainingBreak
    let onResume: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconChip(systemName: TrainingBreakText.icon(of: pause.reason), tone: .inverted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(eyebrow)
                            .pulseEyebrow(PulsePalette.opalMuted)
                        Text(TrainingBreakText.name(of: pause.reason))
                            .font(PulseFont.title(.title2, weight: .semibold))
                            .foregroundStyle(PulsePalette.opalInk)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .opalClearing()
                    Spacer(minLength: 0)
                }
                Text(TrainingBreakText.span(of: pause, now: model.environment.now(), calendar: model.environment.calendar))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.opalInk)
                    .opalClearing()
                Text(TrainingBreakText.explanation(of: pause.reason))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.opalMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .opalClearing()
                buttons
            }
        }
        .accessibilityIdentifier(PlanningIdentifiers.breakCard)
    }

    /// « En pause » while the break runs, « Pause prévue » before it starts.
    private var eyebrow: String {
        model.isPausedToday
            ? String(localized: "En pause", bundle: .module)
            : String(localized: "Pause prévue", bundle: .module)
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button(resumeTitle, action: onResume)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(PlanningIdentifiers.breakResume)
            Button(String(localized: "Modifier", bundle: .module), action: model.editBreak)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(PlanningIdentifiers.breakEdit)
        }
    }

    /// « Reprendre aujourd'hui » ends a running break; « Annuler la pause » removes one that has not started.
    private var resumeTitle: String {
        model.isPausedToday
            ? String(localized: "Reprendre aujourd'hui", bundle: .module)
            : String(localized: "Annuler la pause", bundle: .module)
    }
}

/// The « Faire une pause » sheet: the reason, a quick length, then the first and last days. To show in a `NavigationStack`: it
/// brings « Annuler » and « Enregistrer ».
struct TrainingBreakSheet: View {
    let model: PlanningModel
    @State private var draft: TrainingBreakDraft
    @State private var isSaving = false

    init(model: PlanningModel, draft: TrainingBreakDraft) {
        self.model = model
        _draft = State(initialValue: draft)
    }

    var body: some View {
        Form {
            Section {
                ChoicePills(options: TrainingBreakReason.allCases.map { (value: $0, label: TrainingBreakText.name(of: $0)) },
                            selection: reason, groupLabel: String(localized: "Pourquoi ?", bundle: .module))
                    .padding(.vertical, 6)
            } header: {
                Text(String(localized: "Pourquoi ?", bundle: .module))
            } footer: {
                Text(TrainingBreakText.explanation(of: draft.reason))
                    .foregroundStyle(PulsePalette.muted)
            }
            .listRowBackground(PulsePalette.surface)
            if draft.editing == nil {
                Section {
                    ChoicePills(options: TrainingBreakLength.allCases.map { (value: $0, label: name(of: $0)) },
                                selection: length, groupLabel: String(localized: "Combien de temps ?", bundle: .module))
                        .padding(.vertical, 6)
                } header: {
                    Text(String(localized: "Combien de temps ?", bundle: .module))
                }
                .listRowBackground(PulsePalette.surface)
            }
            datesSection
            if let message = model.errorMessage {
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
        .navigationTitle(draft.editing == nil
            ? String(localized: "Faire une pause", bundle: .module)
            : String(localized: "Modifier la pause", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module)) { model.breakDraft = nil }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module), action: save)
                    .disabled(isSaving)
                    .accessibilityIdentifier(PlanningIdentifiers.breakSave)
            }
        }
        .pulseAnnounceError(model.errorMessage)
        .presentationDetents([.large])
    }

    /// The first day from two weeks back, the last day from the first day or today, whichever comes later, and at most
    /// `UserProfile.maximumBreakDays` days in all.
    private var datesSection: some View {
        let calendar = model.environment.calendar
        let today = calendar.startOfDay(for: model.environment.now())
        let lastFloor = max(draft.firstDay, today)
        return Section {
            DatePicker(String(localized: "Du", bundle: .module), selection: firstDay,
                       in: model.earliestBreakDay...model.latestBreakDay(from: today), displayedComponents: .date)
                .frame(minHeight: 44)
            DatePicker(String(localized: "Au", bundle: .module), selection: $draft.lastDay,
                       in: lastFloor...model.latestBreakDay(from: draft.firstDay), displayedComponents: .date)
                .frame(minHeight: 44)
        }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .listRowBackground(PulsePalette.surface)
    }

    private var reason: Binding<TrainingBreakReason?> {
        Binding(get: { draft.reason }, set: { if let value = $0 { draft.reason = value } })
    }

    /// The quick length matching the chosen days, if any; choosing one sets the last day from the first.
    private var length: Binding<TrainingBreakLength?> {
        Binding(
            get: {
                TrainingBreakLength.allCases.first { length in
                    model.environment.calendar.isDate(model.lastDay(of: length, from: draft.firstDay), inSameDayAs: draft.lastDay)
                }
            },
            set: { value in
                guard let value else { return }
                draft.lastDay = model.lastDay(of: value, from: draft.firstDay)
            })
    }

    /// Moving the first day keeps the length: the last day follows.
    private var firstDay: Binding<Date> {
        Binding(
            get: { draft.firstDay },
            set: { value in
                let calendar = model.environment.calendar
                let start = calendar.startOfDay(for: value)
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: draft.firstDay),
                                                   to: calendar.startOfDay(for: draft.lastDay)).day ?? 0
                draft.firstDay = start
                draft.lastDay = calendar.date(byAdding: .day, value: max(0, days), to: start) ?? start
            })
    }

    /// « Cette semaine », « 1 semaine », « 2 semaines ».
    private func name(of length: TrainingBreakLength) -> String {
        switch length {
        case .thisWeek: String(localized: "Cette semaine", bundle: .module)
        case .oneWeek: String(localized: "1 semaine", bundle: .module)
        case .twoWeeks: String(localized: "2 semaines", bundle: .module)
        }
    }

    private func save() {
        isSaving = true
        model.breakDraft = draft
        Task {
            await model.saveBreak()
            isSaving = false
        }
    }
}

/// « Faire une pause », under the week: holidays, illness or personal reasons.
struct TrainingBreakEntry: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            PulseRow(systemImage: "pause.circle", title: String(localized: "Faire une pause", bundle: .module),
                     detail: String(localized: "Vacances, maladie, perso", bundle: .module))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier(PlanningIdentifiers.breakEntry)
        .accessibilityHint(String(localized: "Tes séances prévues ne comptent plus comme manquées pendant la pause", bundle: .module))
    }
}
