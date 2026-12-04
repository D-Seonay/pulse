import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Moteur d'adaptation

/// L'ajustement automatique et les incréments de charge, par pas de 0,5 kg de 0,5 à 10 kg (de 1 à 25 lb en livres). Les règles
/// anti-interférence suivent, dans leur propre section.
struct AdaptationSettingsSection: View {

    let model: SettingsModel
    let profile: UserProfile

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Ajuster mes séances automatiquement", bundle: .module),
                           isOn: model.binding(profile.adaptationEnabled) { $0.adaptationEnabled = $1 })
            increment(String(localized: "Incrément haut du corps", bundle: .module),
                      value: model.weightBinding(profile.upperIncrementKg, units: units) { $0.upperIncrementKg = $1 })
            increment(String(localized: "Incrément bas du corps", bundle: .module),
                      value: model.weightBinding(profile.lowerIncrementKg, units: units) { $0.lowerIncrementKg = $1 })
        } header: {
            Text(String(localized: "Moteur d'adaptation", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var units: PulseUnits { .current }

    /// `value` est dans l'unité affichée.
    private func increment(_ title: String, value: Binding<Double>) -> some View {
        Stepper(value: value, in: ProfileUnits.incrementRange(units: units), step: ProfileUnits.incrementStep(units: units)) {
            AdaptiveRow { isLarge in
                Text(title)
                    .foregroundStyle(PulsePalette.text)
                if !isLarge { Spacer(minLength: 8) }
                Text(units.displayedWeightText(value.wrappedValue, maxFractionDigits: 1))
                    .font(PulseFont.value(.body))
                    .foregroundStyle(PulsePalette.text)
            }
        }
        // Le titre est le nom, la valeur dite (« 2,5 kilos ») suit chaque ajustement.
        .accessibilityLabel(title)
        .accessibilityValue(PulseSpoken.displayedWeight(value.wrappedValue, units: units))
        .frame(minHeight: 44)
    }
}

// MARK: - Séance

/// L'échauffement automatique, le repos par défaut et ses sons (réglés par appareil), le poids de chaque barre et les disques
/// disponibles.
struct SessionSettingsSection: View {
    /// Les disques du calculateur de disques de la séance (`PlateCalculatorSheet`), du plus lourd au plus léger, en kilos ; en
    /// livres, `ProfileUnits.plateChoices(units:)`. Le poids d'une barre va de 2 à 40 kg par pas de 0,5 kg (de 5 à 90 lb par
    /// livre).
    static let plateChoices: [Double] = ProfileUnits.plateChoices(units: PulseUnits(weightUnit: .kg))

    let model: SettingsModel
    let profile: UserProfile
    /// Réglage de l'appareil, pas du profil : il tient à la façon de poser ce téléphone en salle.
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
                // Lue par VoiceOver comme l'indice de l'interrupteur.
                Text(restFullScreenNote)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            .padding(.bottom, 4)
            let restTitle = String(localized: "Repos par défaut", bundle: .module)
            pills(restTitle, spoken: restTitle) { group in
                ChoicePills(options: SettingsService.restChoices.map { ($0, PulseFormat.restDuration(seconds: $0)) },
                            selection: model.selection(profile.defaultRestSeconds) { $0.defaultRestSeconds = $1 },
                            groupLabel: group, spokenLabel: { ProfileText.restSpoken($0) })
                // Le moteur ne prend ce repos que pour un exercice sans repos au catalogue ; les lignes de routine gardent le leur.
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
            ForEach(BarType.allCases, id: \.self) { bar in
                barStepper(bar)
            }
            pills(ProfileUnits.platesTitle(units: units),
                  spoken: String(localized: "Disques disponibles", bundle: .module)) { group in
                let options = ProfileUnits.plateOptions(units: units, available: profile.availablePlatesKg)
                MultiChoicePills(options: options.map { ($0.kilograms, $0.label) }, selection: plates,
                                 groupLabel: group, spokenLabel: { ProfileText.plateSpoken($0) })
            }
        } header: {
            Text(String(localized: "Séance", bundle: .module))
        } footer: {
            // Le réglage ne coupe que le son joué dans l'app : la notification garde le sien, réglé dans iOS.
            Text(String(
                localized: "Le son respecte le mode silencieux. Écran verrouillé, c'est la notification de fin de repos qui sonne.",
                bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Le poids d'une barre du calculateur : « Barre EZ » et « 10 kg ». La barre de chaque exercice se choisit dans le
    /// calculateur, elle est devinée d'après son matériel ou son nom.
    private func barStepper(_ bar: BarType) -> some View {
        let title = bar.spokenName.prefix(1).uppercased() + bar.spokenName.dropFirst()
        let value = model.weightBinding(profile.barWeightKg(for: bar), units: units) { $0.setBarWeightKg($1, for: bar) }
        return Stepper(value: value, in: ProfileUnits.barRange(units: units), step: ProfileUnits.barStep(units: units)) {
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

    private var units: PulseUnits { .current }

    /// Le titre visible et les pastilles ; VoiceOver lit `spoken` une fois, comme nom du groupe, et chaque pastille avec son unité.
    private func pills(_ title: String, spoken: String, @ViewBuilder content: (String) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .foregroundStyle(PulsePalette.text)
                .accessibilityHidden(true)
            content(spoken)
        }
        .padding(.vertical, 6)
    }

    /// Chaque toucher écrit un changement, pas l'ensemble affiché : le disque basculé est ajouté ou retiré des disques stockés,
    /// donc deux touchers rapprochés ne s'effacent pas. Un disque stocké absent des puces reste.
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

// MARK: - Course

/// Les annonces vocales de la course : une phrase à chaque kilomètre (ou mile), sur le haut-parleur ou le casque. Le réglage est celui de
/// l'appareil, il ne suit pas le profil.
struct RunSettingsSection: View {
    let model: SettingsModel

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Annonces vocales pendant la course", bundle: .module),
                           isOn: Binding(get: { model.announcesKilometres }, set: { model.setAnnouncesKilometres($0) }))
        } header: {
            Text(String(localized: "Course", bundle: .module))
        } footer: {
            Text(ProfileUnits.runAnnouncementsFooter)
        }
        .listRowBackground(PulsePalette.surface)
    }
}

// MARK: - Notifications

/// Le score du matin et son heure plafond, le rappel de check-in, les rappels de compléments, la fin de repos ; un lien vers les
/// réglages d'iOS quand les notifications de Pulse y sont coupées.
struct NotificationSettingsSection: View {
    /// De 6 h à 12 h, par demi-heure.
    static let deadlines = Array(stride(from: SettingsService.deadlineRange.lowerBound,
                                        through: SettingsService.deadlineRange.upperBound, by: 30))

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
        } header: {
            Text(String(localized: "Notifications", bundle: .module))
        } footer: {
            if profile.morningScoreNotification {
                Text(String(localized: "Après l'heure plafond, Pulse n'annonce plus le score du matin.", bundle: .module))
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Sans heure choisie, 10 h (`MorningNotificationRule.defaultDeadlineMinutes`).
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

// MARK: - Éléments communs

/// Un interrupteur de réglage, encre sur papier.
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
    /// Le lien d'un réglage qui s'écrit dès qu'il change : `value` est la valeur affichée, `apply` l'écrit dans le profil.
    func binding<Value: Sendable>(_ value: Value,
                                  apply: @escaping @Sendable (inout UserProfile, Value) -> Void) -> Binding<Value> {
        Binding(get: { value }, set: { newValue in
            Task { await self.update { apply(&$0, newValue) } }
        })
    }

    /// Le lien d'un pas de poids : il montre la valeur stockée (en kilos) dans l’unité affichée (au quart ou au dixième de livre), et
    /// écrit la valeur choisie ramenée en kilos.
    func weightBinding(_ kilograms: Double, units: PulseUnits,
                       apply: @escaping @Sendable (inout UserProfile, Double) -> Void) -> Binding<Double> {
        Binding(get: { ProfileUnits.displayed(kilograms, units: units) }, set: { newValue in
            let stored = units.kilograms(displayed: newValue)
            Task { await self.update { apply(&$0, stored) } }
        })
    }

    /// Le lien d'un interrupteur de notification : allumé, il demande l'autorisation d'iOS si besoin (`setNotification`).
    func notificationBinding(_ value: Bool, apply: @escaping @Sendable (inout UserProfile, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { newValue in
            Task { await self.setNotification(newValue, apply: apply) }
        })
    }

    /// Le même lien pour les puces à choix unique, qui lisent une valeur facultative : un `nil` est ignoré.
    func selection<Value: Sendable>(_ value: Value,
                                    apply: @escaping @Sendable (inout UserProfile, Value) -> Void) -> Binding<Value?> {
        Binding(get: { value }, set: { newValue in
            guard let newValue else { return }
            Task { await self.update { apply(&$0, newValue) } }
        })
    }
}

extension UserProfile {
    /// Ajoute ou retire un disque des disques disponibles ; `SettingsService` trie et filtre ensuite.
    mutating func setPlate(_ plate: Double, available: Bool) {
        availablePlatesKg.removeAll { $0 == plate }
        if available { availablePlatesKg.append(plate) }
    }
}
