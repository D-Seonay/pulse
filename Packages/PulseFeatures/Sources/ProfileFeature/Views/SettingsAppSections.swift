import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

// MARK: - Display

/// The Light, Dark or System appearance (issue #185), the Ivory or Steel mood, the weight unit and the language. The
/// appearance applies to the whole app right away; the live session and its recap stay black.
struct DisplaySettingsSection: View {
    /// The appearances in pill order: Light, Dark, then System.
    static let appearanceOrder: [Appearance] = [.light, .dark, .system]
    nonisolated static let settings: [SettingID] = [.appearance, .theme, .weightUnit, .language]

    let model: SettingsModel
    let profile: UserProfile
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Apparence", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
                ChoicePills(options: Self.appearanceOrder.map { ($0, $0.title) },
                            selection: model.selection(profile.appearance) { $0.appearance = $1 },
                            groupLabel: String(localized: "Apparence", bundle: .module))
            }
            .padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Ambiance", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
                ChoicePills(options: Theme.allCases.map { ($0, $0.title) },
                            selection: model.selection(profile.theme) { $0.theme = $1 },
                            groupLabel: String(localized: "Ambiance", bundle: .module))
            }
            .padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Unité de poids", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
                ChoicePills(options: WeightUnit.allCases.map { ($0, $0.rawValue) }, selection: unitBinding,
                            groupLabel: String(localized: "Unité de poids", bundle: .module)) { unit in
                    PulseSpoken.weightUnitName(units: PulseUnits(weightUnit: unit))
                }
            }
            .padding(.vertical, 6)
            #if canImport(UIKit)
            languageRow
            #endif
        } footer: {
            Text(verbatim: Self.footerText)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Under the section: where the language is changed, then where the distances come from.
    static var footerText: String {
        let language = String(localized: """
            La langue se change dans les réglages d'iOS, sur la page de Pulse : l'app redémarre dans la langue choisie.
            """, bundle: .module)
        let distances = String(localized: "Les distances suivent la région de l'iPhone : kilomètres ou miles.", bundle: .module)
        return "\(language) \(distances)"
    }

    /// The app's language, written in that language, as in the iOS picker.
    static var languageName: String {
        PulseLocale.isFrench() ? "Français" : "English"
    }

    #if canImport(UIKit)
    /// « Langue »: opens the Pulse page in the iOS settings, where the app's own language choice is. iOS restarts the app after
    /// the change; the texts and formats (`PulseLocale`) follow.
    private var languageRow: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
            LabeledContent {
                HStack(spacing: 6) {
                    Text(verbatim: Self.languageName)
                    Image(systemName: "arrow.up.forward.app")
                        .font(.footnote)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(PulsePalette.text2)
            } label: {
                Text(String(localized: "Langue", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Ouvre la page de Pulse dans les réglages d'iOS, où se choisit la langue", bundle: .module))
        .accessibilityIdentifier(ProfileIdentifiers.language)
    }
    #endif

    private var unitBinding: Binding<WeightUnit?> {
        Binding(get: { profile.weightUnit }, set: { unit in
            guard let unit else { return }
            Task { await model.setWeightUnit(unit) }
        })
    }
}

// MARK: - Tips

/// « Revoir les astuces »: the hidden gesture tips, seen or dismissed, come back one at a time, at the right moment
/// (issue #100). Nothing shows here: each tip waits for its screen.
struct TipsSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.reviewTips]

    let review: @MainActor () async -> Void
    @State private var isReviewed = false

    var body: some View {
        Section {
            Button {
                Task {
                    await review()
                    isReviewed = true
                    PulseAnnouncement.post(Self.reviewedText)
                }
            } label: {
                Label(String(localized: "Revoir les astuces", bundle: .module), systemImage: "lightbulb")
                    .foregroundStyle(isReviewed ? PulsePalette.text2 : PulsePalette.text)
            }
            .frame(minHeight: 44)
            .disabled(isReviewed)
            .accessibilityIdentifier(ProfileIdentifiers.reviewTips)
        } header: {
            Text(String(localized: "Astuces", bundle: .module))
        } footer: {
            Text(isReviewed ? Self.reviewedText : Self.footerText)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// What the row does, under the section: when the tips come back, and why the Live Activity one is late.
    static var footerText: String {
        String(localized: """
            Balayer une série, archiver d'un appui long, toucher le calendrier : chaque astuce ne se montre qu'une fois. \
            Revues, elles reviennent tout de suite ou au prochain lancement ; celle de la Live Activity attend une nouvelle \
            séance enregistrée.
            """, bundle: .module)
    }

    /// Said under the row and to VoiceOver once the tips are back in play.
    static var reviewedText: String {
        String(localized: """
            Les astuces reviendront une à la fois, au bon moment : tout de suite ou au prochain lancement. Celle de la Live \
            Activity attend une nouvelle séance enregistrée.
            """, bundle: .module)
    }
}

// MARK: - About

/// The version and build, the link to rate Pulse, the licenses, and the Diagnostic screen (Apple Health, crash and slowness
/// reports), where users go to get it for support.
struct AboutSettingsSection: View {
    nonisolated static let settings: [SettingID] = [.version, .rateApp, .licences, .diagnostics, .medicalNotice]

    let appVersion: String
    let screens: ProfileAppScreens

    var body: some View {
        Section {
            LabeledContent(String(localized: "Version", bundle: .module), value: appVersion)
                .foregroundStyle(PulsePalette.text)
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            if let url = ReviewPrompt.writeReviewURL {
                Link(destination: url) {
                    Label(String(localized: "Noter Pulse", bundle: .module), systemImage: "star")
                        .foregroundStyle(PulsePalette.text)
                }
                .frame(minHeight: 44)
                .accessibilityHint(String(localized: "Ouvre la fiche de Pulse sur l'App Store pour écrire un avis", bundle: .module))
            }
            NavigationLink {
                LicensesView()
            } label: {
                Text(String(localized: "Licences", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(minHeight: 44)
            NavigationLink {
                screens.healthDiagnostics()
            } label: {
                Text(String(localized: "Diagnostic", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(minHeight: 44)
            Text(String(localized: """
                Pulse n'est pas un dispositif médical. \
                Le score et les ajustements sont des repères d'entraînement, pas un avis médical.
                """, bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .listRowBackground(PulsePalette.surface)
    }
}
