import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Settings screen (spec M7 §15), pushed from the Profile page: an index of ten entries in three groups. Each entry
/// recalls the current setting and opens the page of its settings (`SettingsPageView`). A single `SettingsModel` serves
/// the index and the pages: it is read once, on opening, and the summaries follow each write.
struct SettingsScreen: View {
    @State private var model: SettingsModel
    let screens: ProfileAppScreens
    @Environment(\.scenePhase) private var scenePhase

    /// `onProfileSaved` fires after each write: the app takes the theme and first name, the Profile page reloads.
    init(environment: ProfileEnvironment, screens: ProfileAppScreens, onProfileSaved: @escaping @MainActor (UserProfile) -> Void) {
        _model = State(initialValue: SettingsModel(environment: environment, onProfileSaved: onProfileSaved))
        self.screens = screens
    }

    var body: some View {
        list
            .scrollContentBackground(.hidden)
            // Placed here only: the index stays under the open page, a refused setting is announced only once.
            .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
            .pulseScreenBackground(aura: 0.5)
            .navigationTitle(String(localized: "Paramètres", bundle: .module))
            .pulseInlineTitle()
            .onAppear { model.environment.analytics.track(.settingsScreen) }
            .task {
                // On return from a page, nothing is read again except what changes outside Settings (Apple Health access requested
                // from Diagnostic).
                if model.hasLoaded { await model.refreshHealthState() } else { await model.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                // On return from the iOS settings, the message about notifications follows.
                if phase == .active { Task { await model.refreshNotificationStatus() } }
            }
    }

    private var list: some View {
        List {
            // Here, only a failed read: the message of a refused setting shows on its page, which clears it when it
            // closes.
            if let message = model.errorMessage {
                Section {
                    SettingsErrorText(message: message)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if !model.hasLoaded {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .accessibilityLabel(String(localized: "Chargement des réglages", bundle: .module))
                    .listRowBackground(Color.clear)
                entries([.about], profile: nil)
            } else if let profile = model.profile {
                ForEach(SettingsGroup.allCases, id: \.self) { group in
                    entries(group.pages, title: group.title, profile: profile)
                }
            } else {
                entries([.about], profile: nil)
            }
        }
    }

    /// An index group. Without a profile, only « À propos » opens: its summary does not depend on the profile.
    private func entries(_ pages: [SettingsPage], title: String? = nil, profile: UserProfile?) -> some View {
        Section {
            ForEach(pages) { page in
                let summary = profile.map { model.summary(of: page, profile: $0) }
                    ?? SettingsSummary.about(appVersion: model.environment.appVersion)
                NavigationLink {
                    SettingsPageView(page: page, model: model, screens: screens)
                } label: {
                    SettingsEntryRow(page: page, summary: summary)
                }
                .accessibilityIdentifier(page.identifier)
            }
        } header: {
            if let title { Text(title) }
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// An index entry: the icon badge, the title (never truncated) and the summary of the current setting, on two lines at
/// most. VoiceOver reads a single element: « Matériel, barre 20 kilos, 7 disques ».
struct SettingsEntryRow: View {
    let page: SettingsPage
    let summary: SettingsSummaryLine

    var body: some View {
        HStack(spacing: 12) {
            IconChip(systemName: page.systemImage, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary.text)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(page: page, summary: summary))
    }

    /// « Matériel, Barre 20 kilos, 7 disques ».
    static func spoken(page: SettingsPage, summary: SettingsSummaryLine) -> String {
        "\(page.title), \(summary.spoken)"
    }
}

/// The message of a refused setting or a failed read, at the top of the list.
struct SettingsErrorText: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(PulsePalette.bad)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
/// Prepares the preview environment then pushes the screen; `notificationsDenied` shows the link to the iOS settings.
private struct SettingsPreviewHost: View {
    var notificationsDenied = false
    /// A page to show in place of the index.
    var page: SettingsPage?
    @State private var environment: ProfileEnvironment?

    var body: some View {
        NavigationStack {
            if let environment, let page {
                SettingsPagePreview(page: page, environment: environment)
            } else if let environment {
                SettingsScreen(environment: environment, screens: ProfilePreviewSupport.screens) { _ in }
            } else {
                ProgressView()
            }
        }
        .task {
            var environment = await ProfilePreviewSupport.environment()
            let status: NotificationAuthorizationStatus = notificationsDenied ? .denied : .authorized
            environment.notificationStatus = { status }
            // A night, an HRV, a resting heart rate and a weigh-in read this morning; no run, no ride, no body fat.
            let night = ProfilePreviewSupport.day(-1, hour: 23)
            let morning = ProfilePreviewSupport.day(0, hour: 7)
            try? await environment.healthCache.insert([
                CachedHealthSample(kind: .sleep, start: night, end: morning, sleepStage: .core, fetchedAt: morning),
                CachedHealthSample(kind: .sdnn, start: morning, end: morning, value: 52, fetchedAt: morning),
                CachedHealthSample(kind: .restingHeartRate, start: morning, end: morning, value: 54, fetchedAt: morning),
                CachedHealthSample(kind: .bodyMass, start: ProfilePreviewSupport.day(-2, hour: 7),
                                   end: ProfilePreviewSupport.day(-2, hour: 7), value: 78.2, fetchedAt: morning)
            ])
            self.environment = environment
        }
        .preferredColorScheme(.light)
    }
}

/// A single page, on a loaded model: for previews and renders.
struct SettingsPagePreview: View {
    let page: SettingsPage
    @State private var model: SettingsModel

    init(page: SettingsPage, environment: ProfileEnvironment) {
        self.page = page
        _model = State(initialValue: SettingsModel(environment: environment) { _ in })
    }

    var body: some View {
        SettingsPageView(page: page, model: model, screens: ProfilePreviewSupport.screens)
            .task { await model.load() }
    }
}

#Preview("Paramètres") {
    SettingsPreviewHost()
}

#Preview("Paramètres, très grand texte") {
    SettingsPreviewHost()
        .dynamicTypeSize(.accessibility3)
}

#Preview("Paramètres, notifications coupées") {
    SettingsPreviewHost(notificationsDenied: true)
}

#Preview("Paramètres, page Matériel") {
    SettingsPreviewHost(page: .equipment)
}
#endif
