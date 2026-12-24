import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Adaptation

/// « Ajuster mes séances automatiquement ». The anti-interference rules follow on the page, in their own section; the load
/// increment steps are on the Equipment page.
struct AdaptationSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.adaptationEnabled]

    let model: SettingsModel
    let profile: UserProfile

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Ajuster mes séances automatiquement", bundle: .module),
                           isOn: model.binding(profile.adaptationEnabled) { $0.adaptationEnabled = $1 })
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// MARK: - Session

/// Automatic warm-up, full-screen rest, default rest, its sounds and the record sound (set per device).
struct SessionSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.autoWarmup, .restFullScreen, .defaultRest, .restEndSound, .countdownBeeps,
                                                    .recordSound]
    /// The plates of the session's plate calculator (`PlateCalculatorSheet`), heaviest to lightest, in kilograms; in pounds,
    /// `ProfileUnits.plateChoices(units:)`. They are ticked on the Equipment page.
    static let plateChoices: [Double] = ProfileUnits.plateChoices(units: PulseUnits(weightUnit: .kg))

    let model: SettingsModel
    let profile: UserProfile
    /// A device setting, not a profile one: it depends on how this phone is placed in the gym.
    @AppStorage(LiveSessionPreferences.restFullScreenKey) private var restFullScreen = false

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Échauffement automatique", bundle: .module),
                           isOn: model.binding(profile.autoWarmupEnabled) { $0.autoWarmupEnabled = $1 })
            let restFullScreenNote = String(localized: "Le minuteur s'ouvre en grand à chaque série validée, écran allumé.",
                                            bundle: .module)
            VStack(alignment: .leading, spacing: 4) {
                SettingsToggle(title: String(localized: "Repos en plein écran automatiquement", bundle: .module),
                               isOn: $restFullScreen)
                    .accessibilityHint(restFullScreenNote)
                // Read by VoiceOver as the switch hint.
                Text(restFullScreenNote)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            .padding(.bottom, 4)
            let restTitle = String(localized: "Repos par défaut", bundle: .module)
            SettingsPillGroup(title: restTitle, spoken: restTitle) { group in
                ChoicePills(options: SettingsService.restChoices.map { ($0, PulseFormat.restDuration(seconds: $0)) },
                            selection: model.selection(profile.defaultRestSeconds) { $0.defaultRestSeconds = $1 },
                            groupLabel: group, spokenLabel: { ProfileText.restSpoken($0) })
                // The engine only applies this rest to an exercise with no rest in the catalog; routine rows keep their own.
                Text(String(
                    localized: "S'applique aux exercices sans repos conseillé. Les exercices de ton programme gardent leur propre repos.",
                    bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SettingsToggle(title: String(localized: "Son de fin de repos", bundle: .module),
                           isOn: Binding(get: { model.restEndSound }, set: { model.setRestEndSound($0) }))
            SettingsToggle(title: String(localized: "Bips 3-2-1", bundle: .module),
                           isOn: Binding(get: { model.countdownBeeps }, set: { model.setCountdownBeeps($0) }))
            SettingsToggle(title: String(localized: "Son des records", bundle: .module),
                           isOn: Binding(get: { model.recordSound }, set: { model.setRecordSound($0) }))
        } footer: {
            // The setting only mutes the sound played in the app: the notification keeps its own, set in iOS.
            Text(String(
                localized: "Les sons respectent le mode silencieux. Écran verrouillé, c'est la notification de fin de repos qui sonne.",
                bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// MARK: - Equipment

/// The weight of each bar, the available plates and the load increment steps: what you set once, on arriving at a gym. Bars
/// go from 2 to 40 kg in 0.5 kg steps (5 to 90 lb per pound), increments from 0.5 to 10 kg in 0.5 kg steps (1 to 25 lb in
/// pounds).
struct EquipmentSettingsSections: View {
    nonisolated static let settings: [SettingID] = [.barWeights, .availablePlates, .upperIncrement, .lowerIncrement]

    let model: SettingsModel
    let profile: UserProfile

    var body: some View {
        Group {
            Section {
                ForEach(BarType.allCases, id: \.self) { bar in
                    barStepper(bar)
                }
            } header: {
                Text(String(localized: "Barres", bundle: .module))
            }
            Section {
                SettingsPillGroup(title: ProfileUnits.platesTitle(units: units),
                                  spoken: String(localized: "Disques disponibles", bundle: .module)) { group in
                    let options = ProfileUnits.plateOptions(units: units, available: profile.availablePlatesKg)
                    MultiChoicePills(options: options.map { ($0.kilograms, $0.label) }, selection: plates,
                                     groupLabel: group, spokenLabel: { ProfileText.plateSpoken($0) })
                }
            }
            Section {
                stepper(String(localized: "Incrément haut du corps", bundle: .module),
                        value: model.weightBinding(profile.upperIncrementKg, units: units) { $0.upperIncrementKg = $1 },
                        range: ProfileUnits.incrementRange(units: units), step: ProfileUnits.incrementStep(units: units))
                stepper(String(localized: "Incrément bas du corps", bundle: .module),
                        value: model.weightBinding(profile.lowerIncrementKg, units: units) { $0.lowerIncrementKg = $1 },
                        range: ProfileUnits.incrementRange(units: units), step: ProfileUnits.incrementStep(units: units))
            } header: {
                Text(String(localized: "Hausse de charge", bundle: .module))
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var units: PulseUnits { .current }

    /// The weight of one calculator bar: « Barre EZ » and « 10 kg ». Each exercise's bar is chosen in the calculator, guessed
    /// from its equipment or its name.
    private func barStepper(_ bar: BarType) -> some View {
        stepper(bar.spokenName.prefix(1).uppercased() + bar.spokenName.dropFirst(),
                value: model.weightBinding(profile.barWeightKg(for: bar), units: units) { $0.setBarWeightKg($1, for: bar) },
                range: ProfileUnits.barRange(units: units), step: ProfileUnits.barStep(units: units))
    }

    /// `value` is in the displayed unit. The title is the name, the spoken value (« 2,5 kilos ») follows each adjustment.
    private func stepper(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            AdaptiveRow { isLarge in
                Text(title)
                    .foregroundStyle(PulsePalette.text)
                if !isLarge { Spacer(minLength: 8) }
                Text(units.displayedWeightText(value.wrappedValue, maxFractionDigits: 1))
                    .font(PulseFont.value(.body))
                    .foregroundStyle(PulsePalette.text)
            }
        }
        .accessibilityLabel(title)
        .accessibilityValue(PulseSpoken.displayedWeight(value.wrappedValue, units: units))
        .frame(minHeight: 44)
    }

    /// Each tap writes a change, not the displayed set: the toggled plate is added to or removed from the stored plates, so two
    /// quick taps do not erase each other. A stored plate missing from the chips stays.
    private var plates: Binding<Set<Double>> {
        let shown = Set(profile.availablePlatesKg)
        return Binding(get: { shown }, set: { [model] newValue in
            for plate in newValue.subtracting(shown) {
                Task { await model.update { $0.setPlate(plate, available: true) } }
            }
            for plate in shown.subtracting(newValue) {
                Task { await model.update { $0.setPlate(plate, available: false) } }
            }
        })
    }
}

/// The visible title and the chips of a choice; VoiceOver reads `spoken` once, as the group name, and each chip with its
/// unit.
struct SettingsPillGroup<Content: View>: View {
    let title: String
    let spoken: String
    @ViewBuilder let content: (String) -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .foregroundStyle(PulsePalette.text)
                .accessibilityHidden(true)
            content(spoken)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Run

/// The run's voice announcements: one sentence at each kilometer (or mile), on the speaker or the headphones. The setting is
/// the device's, it does not follow the profile.
struct RunSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.runAnnouncements]

    let model: SettingsModel

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Annonces vocales pendant la course", bundle: .module),
                           isOn: Binding(get: { model.announcesKilometres }, set: { model.setAnnouncesKilometres($0) }))
        } footer: {
            Text(ProfileUnits.runAnnouncementsFooter)
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// MARK: - Notifications

/// The morning score and its cutoff time, the check-in reminder, supplement reminders, end of rest, the week recap; a link to
/// the iOS settings when Pulse notifications are turned off there.
struct NotificationSettingsSection: View {
    /// From 6:00 to 12:00, in half-hour steps.
    static let deadlines = Array(stride(from: SettingsService.deadlineRange.lowerBound,
                                        through: SettingsService.deadlineRange.upperBound, by: 30))
    nonisolated static let settings: [SettingID] = [.morningScore, .morningDeadline, .checkInReminder, .checkInReminderTime,
                                        .supplementReminders, .restEndNotification, .weekReviewReminder,
                                        .weekReviewReminderTime]

    let model: SettingsModel
    let profile: UserProfile
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            if model.notificationsDenied { denied }
            SettingsToggle(title: String(localized: "Score du matin", bundle: .module),
                           isOn: model.notificationBinding(profile.morningScoreNotification) { $0.morningScoreNotification = $1 })
            if profile.morningScoreNotification {
                Picker(selection: deadline) {
                    ForEach(Self.deadlines, id: \.self) { Text(PulseFormat.duration(minutes: $0)).tag($0) }
                } label: {
                    Text(String(localized: "Heure plafond", bundle: .module))
                        .foregroundStyle(PulsePalette.text)
                }
                .pickerStyle(.menu)
                .tint(PulsePalette.text2)
                .accessibilityValue(ProfileText.clockSpoken(
                    minutes: profile.morningScoreDeadlineMinutes ?? MorningNotificationRule.defaultDeadlineMinutes))
                .frame(minHeight: 44)
            }
            if let checkIn = model.checkInReminder { CheckInReminderRows(model: model, settings: checkIn) }
            SettingsToggle(title: String(localized: "Rappels de compléments", bundle: .module),
                           isOn: model.notificationBinding(profile.supplementRemindersEnabled) {
                               $0.supplementRemindersEnabled = $1
                           })
            SettingsToggle(title: String(localized: "Fin de repos", bundle: .module),
                           isOn: model.notificationBinding(profile.restTimerNotificationEnabled) {
                               $0.restTimerNotificationEnabled = $1
                           })
            if let weekReview = model.weekReviewReminder { WeekReviewReminderRows(model: model, settings: weekReview) }
        } footer: {
            if profile.morningScoreNotification {
                Text(String(localized: "Après l'heure plafond, Pulse n'annonce plus le score du matin.", bundle: .module))
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// With no chosen time, 10:00 (`MorningNotificationRule.defaultDeadlineMinutes`).
    private var deadline: Binding<Int> {
        model.binding(profile.morningScoreDeadlineMinutes ?? MorningNotificationRule.defaultDeadlineMinutes) {
            $0.morningScoreDeadlineMinutes = $1
        }
    }

    private var denied: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Les notifications de Pulse sont coupées dans les réglages d'iOS.", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.signal)
                .fixedSize(horizontal: false, vertical: true)
            #if canImport(UIKit)
            Button(String(localized: "Ouvrir les réglages d'iOS", bundle: .module)) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(PillButtonStyle())
            #endif
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Shared elements

/// A setting switch, ink on paper.
struct SettingsToggle: View {
    let title: String
    let isOn: Binding<Bool>

    var body: some View {
        Toggle(isOn: isOn) {
            Text(title)
                .foregroundStyle(PulsePalette.text)
        }
        .tint(PulsePalette.ink)
        .frame(minHeight: 44)
    }
}

extension SettingsModel {
    /// Binding of a setting written as soon as it changes: `value` is the displayed value, `apply` writes it to the profile.
    func binding<Value: Sendable>(_ value: Value,
                                  apply: @escaping @Sendable (inout UserProfile, Value) -> Void) -> Binding<Value> {
        Binding(get: { value }, set: { newValue in
            Task { await self.update { apply(&$0, newValue) } }
        })
    }

    /// The binding of a weight step: it shows the stored value (in kilos) in the displayed unit (to the quarter or tenth of a
    /// pound), and writes the chosen value converted back to kilos.
    func weightBinding(_ kilograms: Double, units: PulseUnits,
                       apply: @escaping @Sendable (inout UserProfile, Double) -> Void) -> Binding<Double> {
        Binding(get: { ProfileUnits.displayed(kilograms, units: units) }, set: { newValue in
            let stored = units.kilograms(displayed: newValue)
            Task { await self.update { apply(&$0, stored) } }
        })
    }

    /// The binding of a notification switch: turned on, it asks iOS for permission if needed (`setNotification`).
    func notificationBinding(_ value: Bool, apply: @escaping @Sendable (inout UserProfile, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { newValue in
            Task { await self.setNotification(newValue, apply: apply) }
        })
    }

    /// The same binding for single-choice chips, which read an optional value: a `nil` is ignored.
    func selection<Value: Sendable>(_ value: Value,
                                    apply: @escaping @Sendable (inout UserProfile, Value) -> Void) -> Binding<Value?> {
        Binding(get: { value }, set: { newValue in
            guard let newValue else { return }
            Task { await self.update { apply(&$0, newValue) } }
        })
    }
}

extension UserProfile {
    /// Adds or removes a plate from the available plates; `SettingsService` then sorts and filters.
    mutating func setPlate(_ plate: Double, available: Bool) {
        availablePlatesKg.removeAll { $0 == plate }
        if available { availablePlatesKg.append(plate) }
    }
}
