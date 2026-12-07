import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

// MARK: - Affichage

/// L'apparence Clair, Sombre ou Système (issue #185), l'ambiance Ivoire ou Acier, l'unité de poids et la langue. L'apparence
/// s'applique tout de suite à toute l'app ; la séance en direct et son récap restent noirs.
struct DisplaySettingsSection: View {
    /// Les apparences dans l'ordre des pilules : Clair, Sombre, puis Système.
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

    /// Sous la section : où se change la langue, puis d'où viennent les distances.
    static var footerText: String {
        let language = String(localized: """
            La langue se change dans les réglages d'iOS, sur la page de Pulse : l'app redémarre dans la langue choisie.
            """, bundle: .module)
        let distances = String(localized: "Les distances suivent la région de l'iPhone : kilomètres ou miles.", bundle: .module)
        return "\(language) \(distances)"
    }

    /// La langue de l'app, écrite dans cette langue, comme dans le choix d'iOS.
    static var languageName: String {
        PulseLocale.isFrench() ? "Français" : "English"
    }

    #if canImport(UIKit)
    /// « Langue » : ouvre la page de Pulse dans les réglages d'iOS, où se trouve le choix de langue propre à l'app. iOS relance
    /// l'app après le changement ; les textes et les formats (`PulseLocale`) suivent.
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

// MARK: - Astuces

/// « Revoir les astuces » : les astuces des gestes cachés, vues ou fermées, reviennent une à la fois, au bon moment
/// (issue #100). Rien ne se montre ici : chaque astuce attend son écran.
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

    /// Ce que la ligne fait, sous la section : quand les astuces reviennent, et pourquoi celle de la Live Activity tarde.
    static var footerText: String {
        String(localized: """
            Balayer une série, archiver d'un appui long, toucher le calendrier : chaque astuce ne se montre qu'une fois. \
            Revues, elles reviennent tout de suite ou au prochain lancement ; celle de la Live Activity attend une nouvelle \
            séance enregistrée.
            """, bundle: .module)
    }

    /// Dit sous la ligne et à VoiceOver une fois les astuces remises en jeu.
    static var reviewedText: String {
        String(localized: """
            Les astuces reviendront une à la fois, au bon moment : tout de suite ou au prochain lancement. Celle de la Live \
            Activity attend une nouvelle séance enregistrée.
            """, bundle: .module)
    }
}

// MARK: - À propos

/// La version et le build, le lien pour noter Pulse, les licences, et l'écran Diagnostic (Apple Santé, rapports de plantage
/// et de lenteur), où l'on vient le chercher pour l'assistance.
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
