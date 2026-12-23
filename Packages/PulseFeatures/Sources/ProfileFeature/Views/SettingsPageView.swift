import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// A Settings page: the settings of one topic, in a list styled like the Weight screen and the program editor.
/// Each setting is written as soon as it changes (text fields on validation or when they lose focus); a refused setting
/// shows its message at the top of the page, the list scrolls up to it so it is seen, and the screen goes back to the stored value.
/// The model is the index's: nothing is read again when the page opens.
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
                // A refused setting is often set far down: the list scrolls up to its message.
                // The message was just inserted: wait for the next turn, so that its row exists, before scrolling up to it.
                .onChange(of: model.failureCount) {
                    Task { @MainActor in
                        PulseMotion.perform(.default, reduceMotion: reduceMotion) { proxy.scrollTo(Self.errorID, anchor: .top) }
                    }
                }
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(page.title)
        .pulseInlineTitle()
        // The message of another page, or of a previous visit, does not carry here; this page's does not stay on the index.
        .onAppear {
            model.dismissError()
            model.environment.analytics.track(.settingsPageScreen(page.rawValue))
        }
        .onDisappear { model.dismissError() }
        .task {
            // Access to Apple Health may have been requested elsewhere (Diagnostic, check-in banner) since the page opened.
            if page == .health { await model.refreshHealthState() }
        }
        .onChange(of: scenePhase) { _, phase in
            // On return from the iOS settings, the message about notifications follows.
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

    /// The page's sections, in the order of `SettingsPage.settings`.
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

    /// The pages of the « Entraînement » group.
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
