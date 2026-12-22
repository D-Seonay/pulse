import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// L'écran Paramètres (spec M7 §15), poussé depuis la page Profil : un sommaire de dix entrées en trois groupes. Chaque entrée
/// rappelle le réglage en cours et ouvre la page de ses réglages (`SettingsPageView`). Un seul `SettingsModel` sert le sommaire
/// et les pages : il est lu une fois, à l'ouverture, et les résumés suivent chaque écriture.
struct SettingsScreen: View {
    @State private var model: SettingsModel
    let screens: ProfileAppScreens
    @Environment(\.scenePhase) private var scenePhase

    /// `onProfileSaved` part après chaque écriture : l'app reprend le thème et le prénom, la page Profil se recharge.
    init(environment: ProfileEnvironment, screens: ProfileAppScreens, onProfileSaved: @escaping @MainActor (UserProfile) -> Void) {
        _model = State(initialValue: SettingsModel(environment: environment, onProfileSaved: onProfileSaved))
        self.screens = screens
    }

    var body: some View {
        list
            .scrollContentBackground(.hidden)
            // Posée ici seulement : le sommaire reste sous la page ouverte, un réglage refusé n'est annoncé qu'une fois.
            .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
            .pulseScreenBackground(aura: 0.5)
            .navigationTitle(String(localized: "Paramètres", bundle: .module))
            .pulseInlineTitle()
            .onAppear { model.environment.analytics.track(.settingsScreen) }
            .task {
                // Au retour d'une page, rien n'est relu sauf ce qui change hors des Paramètres (l'accès à Apple Santé demandé
                // depuis le Diagnostic).
                if model.hasLoaded { await model.refreshHealthState() } else { await model.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                // Au retour des réglages d'iOS, le message sur les notifications suit.
                if phase == .active { Task { await model.refreshNotificationStatus() } }
            }
    }

    private var list: some View {
        List {
            // Ici, seulement une lecture en échec : le message d'un réglage refusé s'affiche sur sa page, qui l'efface en
            // se fermant.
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

    /// Un groupe du sommaire. Sans profil, seule « À propos » s'ouvre : son résumé ne dépend pas du profil.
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

/// Une entrée du sommaire : la pastille d'icône, le titre (jamais tronqué) et le résumé du réglage en cours, sur deux lignes au
/// plus. VoiceOver lit un seul élément : « Matériel, barre 20 kilos, 7 disques ».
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

/// Le message d'un réglage refusé ou d'une lecture en échec, en tête de liste.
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
/// Prépare l'environnement de l'aperçu puis pousse l'écran ; `notificationsDenied` montre le lien vers les réglages d'iOS.
private struct SettingsPreviewHost: View {
    var notificationsDenied = false
    /// Une page à montrer à la place du sommaire.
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
            // Une nuit, une VFC, une FC au repos et une pesée lues ce matin ; ni course, ni vélo, ni masse grasse.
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

/// Une page seule, sur un modèle chargé : pour les aperçus et les rendus.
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
