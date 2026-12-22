import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// Une page des Paramètres : les réglages d'un sujet, dans une liste stylée comme l'écran Poids et l'éditeur de programme.
/// Chaque réglage s'écrit dès qu'il change (les champs de texte à la validation ou quand ils perdent le focus) ; un réglage
/// refusé affiche son message en tête de la page, la liste y remonte pour qu'il se voie, et l'écran revient à la valeur stockée.
/// Le modèle est celui du sommaire : rien n'est relu en ouvrant la page.
struct SettingsPageView: View {
    let page: SettingsPage
    let model: SettingsModel
    let screens: ProfileAppScreens
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let errorID = "settings.error"

    var body: some View {
        ScrollViewReader { proxy in
            list
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                // Un réglage refusé se règle souvent loin en bas : la liste remonte jusqu'à son message.
                // Le message vient d'être inséré : on attend le tour suivant, que sa ligne existe, avant d'y remonter.
                .onChange(of: model.failureCount) {
                    Task { @MainActor in
                        PulseMotion.perform(.default, reduceMotion: reduceMotion) { proxy.scrollTo(Self.errorID, anchor: .top) }
                    }
                }
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(page.title)
        .pulseInlineTitle()
        // Le message d'une autre page, ou d'une visite précédente, ne suit pas ici ; celui de cette page ne reste pas au sommaire.
        .onAppear {
            model.dismissError()
            model.environment.analytics.track(.settingsPageScreen(page.rawValue))
        }
        .onDisappear { model.dismissError() }
        .task {
            // L'accès à Apple Santé peut avoir été demandé ailleurs (Diagnostic, bannière du check-in) depuis l'ouverture.
            if page == .health { await model.refreshHealthState() }
        }
        .onChange(of: scenePhase) { _, phase in
            // Au retour des réglages d'iOS, le message sur les notifications suit.
            if phase == .active, page == .notifications { Task { await model.refreshNotificationStatus() } }
        }
    }

    private var list: some View {
        List {
            if let message = model.errorMessage {
                Section {
                    SettingsErrorText(message: message)
                        .id(Self.errorID)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if page == .about {
                AboutSettingsSection(appVersion: model.environment.appVersion, screens: screens)
                UsageStatisticsSection(model: model)
            } else if let profile = model.profile {
                sections(profile)
            }
        }
    }

    /// Les sections de la page, dans l'ordre de `SettingsPage.settings`.
    @ViewBuilder
    private func sections(_ profile: UserProfile) -> some View {
        switch page {
        case .adaptation, .session, .equipment, .run:
            trainingSections(profile)
        case .profile:
            ProfileSettingsSection(model: model, profile: profile)
        case .health:
            HealthSettingsSection(model: model)
        case .sleep:
            SleepSettingsSection(model: model, profile: profile)
        case .notifications:
            NotificationSettingsSection(model: model, profile: profile)
        case .display:
            DisplaySettingsSection(model: model, profile: profile)
            if let reviewTips = screens.reviewTips {
                TipsSettingsSection(review: reviewTips)
            }
        case .about:
            EmptyView()
        }
    }

    /// Les pages du groupe « Entraînement ».
    @ViewBuilder
    private func trainingSections(_ profile: UserProfile) -> some View {
        switch page {
        case .adaptation:
            AdaptationSettingsSection(model: model, profile: profile)
            AntiInterferenceSection(disabled: profile.antiInterferenceRulesDisabled) { rule, enabled in
                Task { await model.update { $0.setRule(rule, enabled: enabled) } }
            }
        case .session:
            SessionSettingsSection(model: model, profile: profile)
        case .equipment:
            EquipmentSettingsSections(model: model, profile: profile)
        case .run:
            RunSettingsSection(model: model)
        default:
            EmptyView()
        }
    }
}
