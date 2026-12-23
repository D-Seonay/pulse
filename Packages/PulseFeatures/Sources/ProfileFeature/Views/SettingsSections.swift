import CheckInFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

// MARK: - My profile

/// First name, birth date, sex and height (`SettingsHeightRow`). The first name is written on validation or when the field
/// loses focus.
struct ProfileSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.firstName, .birthDate, .sex, .trainingAge, .height]

    let model: SettingsModel
    let profile: UserProfile
    /// « Renseigner » opens a picker; nothing is written before « Enregistrer ».
    @State private var isPickingBirthDate = false
    @State private var pendingBirthDate = Date()

    var body: some View {
        Section {
            SettingsTextField(title: String(localized: "Prénom", bundle: .module),
                              prompt: String(localized: "Facultatif", bundle: .module), stored: profile.firstName ?? "",
                              isNumeric: false) { [model] text in
                await model.update { $0.firstName = text }
                return model.profile?.firstName ?? ""
            }
            birthDate
            Picker(selection: sex) {
                ForEach(Sex.allCases, id: \.self) { Text(ProfileText.sex($0)).tag($0) }
            } label: {
                Text(String(localized: "Sexe", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .pickerStyle(.menu)
            .tint(PulsePalette.text2)
            .frame(minHeight: 44)
            // The woman figure chosen: « Tenir compte de mon cycle » is offered here too, off by default (#243).
            if profile.sex == .female {
                CycleSettingsRows(model: model, explanation: CycleSettingsText.profileOffer, showsReading: false)
            }
            trainingAge
            SettingsHeightRow(model: model, heightCm: profile.heightCm)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Without a date, « Renseigner » opens a picker set to 30 years before today, like onboarding, and writes only on
    /// « Enregistrer »; never after today.
    @ViewBuilder
    private var birthDate: some View {
        let calendar = model.environment.calendar
        let today = model.environment.now()
        if let birthDate = profile.birthDate {
            DatePicker(selection: Binding(get: { birthDate }, set: { date in
                Task { await model.update { $0.birthDate = date } }
            }), in: ...today, displayedComponents: .date) {
                birthDateLabel
            }
            .accessibilityLabel(String(localized: "Date de naissance", bundle: .module))
            .accessibilityHint(ProfileText.birthDateHint)
            .environment(\.locale, PulseLocale.current)
            .environment(\.calendar, calendar)
            .environment(\.timeZone, calendar.timeZone)
            .frame(minHeight: 44)
        } else {
            Button {
                pendingBirthDate = calendar.date(byAdding: .year, value: -30, to: calendar.startOfDay(for: today)) ?? today
                isPickingBirthDate = true
            } label: {
                AdaptiveRow { isLarge in
                    birthDateLabel
                    if !isLarge { Spacer(minLength: 8) }
                    Text(String(localized: "Renseigner", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            .frame(minHeight: 44)
            .accessibilityLabel(String(localized: "Renseigner la date de naissance", bundle: .module))
            .accessibilityHint(ProfileText.birthDateHint)
            .sheet(isPresented: $isPickingBirthDate) { birthDateSheet(calendar: calendar, today: today) }
        }
    }

    /// The « Renseigner » picker: the proposed date is adjusted, then « Enregistrer » writes it; « Annuler » writes nothing.
    private func birthDateSheet(calendar: Calendar, today: Date) -> some View {
        NavigationStack {
            Form {
                DatePicker(String(localized: "Date de naissance", bundle: .module), selection: $pendingBirthDate, in: ...today,
                           displayedComponents: .date)
                    .environment(\.locale, PulseLocale.current)
                    .environment(\.calendar, calendar)
                    .environment(\.timeZone, calendar.timeZone)
                    .frame(minHeight: 44)
                    .listRowBackground(PulsePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(PulsePalette.background)
            .navigationTitle(String(localized: "Date de naissance", bundle: .module))
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { isPickingBirthDate = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer", bundle: .module)) {
                        let date = pendingBirthDate
                        isPickingBirthDate = false
                        Task { await model.update { $0.birthDate = date } }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var birthDateLabel: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "Date de naissance", bundle: .module))
                .foregroundStyle(PulsePalette.text)
            Text(String(localized: "sert à la FC max des courses", bundle: .module))
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
        }
    }

    private var sex: Binding<Sex> {
        Binding(get: { profile.sex }, set: { value in Task { await model.update { $0.sex = value } } })
    }

    /// Lifting experience (issue #150), editable at any time: it dates the start of training for the projected trend.
    /// « Non renseignée » clears it.
    private var trainingAge: some View {
        Picker(selection: Binding(get: { profile.trainingAge }, set: { [model] value in
            let now = model.environment.now()
            Task { await model.update { $0.setTrainingAge(value, at: now) } }
        })) {
            Text(String(localized: "Non renseignée", bundle: .module)).tag(TrainingAge?.none)
            ForEach(TrainingAge.allCases, id: \.self) { Text($0.localizedName).tag(TrainingAge?.some($0)) }
        } label: {
            Text(String(localized: "Ancienneté en musculation", bundle: .module))
                .foregroundStyle(PulsePalette.text)
        }
        .pickerStyle(.menu)
        .tint(PulsePalette.text2)
        .frame(minHeight: 44)
    }

}

/// A text field that writes only on validation or when it loses focus, never on each keystroke. `onCommit` writes the text
/// and returns the value stored afterwards: the field takes it back, even when the text was refused.
struct SettingsTextField: View {
    let title: String
    /// The name read by VoiceOver when it says more than the title (« Taille, en centimètres »); the visible unit is muted.
    var spokenTitle: String?
    let prompt: String
    let stored: String
    var unit: String?
    let isNumeric: Bool
    let onCommit: (String) async -> String
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        AdaptiveRow { isLarge in
            Text(title)
                .foregroundStyle(PulsePalette.text)
                .accessibilityHidden(true)
            if !isLarge { Spacer(minLength: 8) }
            HStack(spacing: 8) {
                field
                    .multilineTextAlignment(isLarge ? .leading : .trailing)
                    .foregroundStyle(PulsePalette.text)
                    .focused($isFocused)
                    .onSubmit { isFocused = false }
                if let unit {
                    Text(unit)
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(minHeight: 44)
        // The whole row is tappable, not only the height of the text.
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
        .onChange(of: stored, initial: true) { _, value in
            if !isFocused { text = value }
        }
    }

    @ViewBuilder
    private var field: some View {
        let label = TextField(spokenTitle ?? title, text: $text, prompt: Text(prompt))
        if isNumeric {
            label
                .pulseNumericKeyboard()
                .toolbar {
                    #if os(iOS)
                    // The decimal keyboard has no Return key.
                    ToolbarItemGroup(placement: .keyboard) {
                        if isFocused {
                            Spacer()
                            Button(String(localized: "OK", bundle: .module)) { isFocused = false }
                        }
                    }
                    #endif
                }
        } else {
            label
                .pulseGivenNameField()
                .submitLabel(.done)
        }
    }

    private func commit() {
        guard text != stored else { return }
        let submitted = text
        Task {
            let value = await onCommit(submitted)
            if !isFocused { text = value }
        }
    }
}

// MARK: - Apple Health

/// One row per type read, the last read and « Relire maintenant »; the diagnostic is in « À propos ». HealthKit does not say
/// whether reading is refused: the screen gives the last data read, never a permission (spec M7 §14). As long as Pulse
/// has never requested access (step skipped in onboarding), the section starts with « Connecter Apple Santé »: iOS does not
/// list the app in Health before this request. Once done, the section footer points to Health → Sharing.
struct HealthSettingsSection: View {
    /// The order from the spec: sleep and variability first, the body at the end.
    static let order: [HealthSampleKind] = [.sleep, .sdnn, .restingHeartRate, .run, .ride, .bodyMass, .bodyFat]
    nonisolated static let settings: [SettingID] = [.healthConnect, .healthKinds, .healthRefresh, .noWatch, .considerCycle]

    let model: SettingsModel
    /// « Je n'ai pas de montre », also offered on the check-in banner on the home screen.
    @AppStorage(CheckInPreferences.noWatchKey) private var noWatch = false

    var body: some View {
        Section {
            if !model.healthAccessRequested { connectButton }
            if let health = model.health {
                ForEach(Self.order, id: \.self) { kind in
                    row(kind, latest: health.kinds.first { $0.kind == kind }?.latest)
                }
                Text(lastRead(health.lastRead))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .frame(minHeight: 32)
                    .accessibilityLabel(ProfileText.lastReadSpoken(health.lastRead, calendar: model.environment.calendar,
                                                                   today: model.environment.now()))
            } else {
                Text(String(localized: "Pulse n'a pas pu lire l'état d'Apple Santé.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
            Button {
                Task { await model.refreshHealth() }
            } label: {
                HStack {
                    Text(String(localized: "Relire maintenant", bundle: .module))
                        .foregroundStyle(PulsePalette.text)
                    Spacer(minLength: 8)
                    if model.isRefreshingHealth {
                        ProgressView()
                            .accessibilityLabel(ProfileText.healthReadStarted)
                    }
                }
            }
            .disabled(model.isRefreshingHealth)
            .frame(minHeight: 44)
            // The read starts with one tap and ends without the focus moving: start and end are announced. Set on this one
            // button, not on the section (a section modifier repeats per row).
            .onChange(of: model.isRefreshingHealth) { _, isRefreshing in
                PulseAnnouncement.post(isRefreshing ? ProfileText.healthReadStarted : ProfileText.healthReadFinished)
            }
            noWatchRows
            CycleSettingsRows(model: model, explanation: CycleSettingsText.explanation)
        } footer: {
            Text(footer)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Without a watch or band, the morning check-in banner no longer asks whether the watch is dead. Kept on this iPhone.
    @ViewBuilder
    private var noWatchRows: some View {
        SettingsToggle(title: String(localized: "Je n'ai pas de montre", bundle: .module), isOn: $noWatch)
        Text(String(localized: "Sans montre ni bracelet, le check-in du matin ne te demande plus si ta montre est déchargée.",
                    bundle: .module))
            .font(.footnote)
            .foregroundStyle(PulsePalette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Requests access to Apple Health (the iOS sheet), then reads the day again: « Relire maintenant » shows the read in progress.
    private var connectButton: some View {
        Button {
            Task { await model.connectHealth() }
        } label: {
            HStack {
                Text(String(localized: "Connecter Apple Santé", bundle: .module))
                    .fontWeight(.semibold)
                    .foregroundStyle(PulsePalette.text)
                Spacer(minLength: 8)
                if model.isConnectingHealth {
                    ProgressView()
                        .accessibilityHidden(true)
                }
            }
        }
        .disabled(model.isConnectingHealth)
        .frame(minHeight: 44)
        .accessibilityHint(String(localized: "Ouvre la demande d'accès d'Apple Santé", bundle: .module))
        .accessibilityIdentifier(ProfileIdentifiers.connectHealth)
    }

    /// Before the request: why connect. After: where to check access, which HealthKit does not tell Pulse.
    private var footer: String {
        guard model.healthAccessRequested else {
            return String(
                localized: "Pulse n'a pas encore demandé l'accès à Apple Santé. Connecte-le pour mesurer ta récupération chaque matin.",
                bundle: .module)
        }
        return String(
            localized: "Apple Santé ne dit pas à Pulse si l'accès est refusé. Pour le vérifier : Santé → Partage → Apps → Pulse.",
            bundle: .module)
    }

    private func row(_ kind: HealthSampleKind, latest: Date?) -> some View {
        AdaptiveRow(spacing: 12) { isLarge in
            Text(ProfileText.healthKind(kind))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            if !isLarge { Spacer(minLength: 8) }
            Text(latestText(latest))
                .font(.footnote)
                .foregroundStyle(latest == nil ? PulsePalette.muted : PulsePalette.text2)
                .multilineTextAlignment(isLarge ? .leading : .trailing)
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProfileText.healthRowSpoken(kind, latest: latest, calendar: model.environment.calendar,
                                                        today: model.environment.now()))
    }

    private func latestText(_ latest: Date?) -> String {
        guard let latest else { return String(localized: "Aucune donnée lue", bundle: .module) }
        let day = ProfileText.shortDate(latest, calendar: model.environment.calendar, today: model.environment.now())
        return String(localized: "dernière donnée le \(day)", bundle: .module)
    }

    /// `HealthReadStatus.lastRead` dates the last data that arrived in the cache, not the last Apple Health read: a read that
    /// brings nothing back does not change it.
    private func lastRead(_ date: Date?) -> String {
        guard let date else { return String(localized: "Dernière donnée reçue : jamais", bundle: .module) }
        return String(localized: "Dernière donnée reçue : \(ProfileText.dateTime(date, calendar: model.environment.calendar))",
                      bundle: .module)
    }
}
