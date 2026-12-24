import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The My Data screen (spec M7 §16), pushed from the Profile page: what the phone stores and the iCloud state, exports
/// through the share sheet, full deletion (the app provides the confirmation), the links and, in DEBUG, the tools.
struct MyDataScreen: View {
    @State private var model: MyDataModel
    @State private var showsErase = false
    @State private var exporting: ExportFormat?
    let environment: ProfileEnvironment
    let screens: ProfileAppScreens
    /// Fires once everything is deleted: the app returns to onboarding.
    let onErased: () async -> Void

    init(environment: ProfileEnvironment, screens: ProfileAppScreens, onErased: @escaping () async -> Void) {
        _model = State(initialValue: MyDataModel(environment: environment))
        self.environment = environment
        self.screens = screens
        self.onErased = onErased
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
            phoneSection
            exportSection
            if let train = environment.train { HevyImportSection(train: train) }
            eraseSection
            linksSection
            if let dataDebug = screens.dataDebug {
                developmentSection(dataDebug)
            }
        }
        .scrollContentBackground(.hidden)
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(String(localized: "Mes données", bundle: .module))
        .pulseInlineTitle()
        .sheet(isPresented: $showsErase) { screens.eraseConfirmation(onErased) }
        .task { await model.refresh() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
        // An export runs, then its share button pops up: start and end are announced.
        .onChange(of: model.isBusy) { _, isBusy in
            if isBusy { PulseAnnouncement.post(ProfileText.exportStarted) }
        }
        .onChange(of: model.shareURL) { _, url in
            if url != nil { PulseAnnouncement.post(ProfileText.exportReady) }
        }
    }

    // MARK: On this phone

    private var phoneSection: some View {
        Section {
            countRow(String(localized: "Séances", bundle: .module), .workoutSessions)
            countRow(String(localized: "Scores", bundle: .module), .dailyRecoveries)
            countRow(String(localized: "Pesées", bundle: .module), .bodyMeasurements)
            countRow(String(localized: "Compléments", bundle: .module), .supplements)
            countRow(String(localized: "Échantillons Apple Santé", bundle: .module), .cachedHealthSamples)
            Text(MyDataModel.cloudText(model.cloudStatus))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44, alignment: .leading)
            // The last successful sync, or what blocks it and what to do.
            if let sync = model.syncText(now: environment.now()) {
                Text(sync)
                    .font(.footnote)
                    .foregroundStyle(model.syncStatus?.lastError == nil ? PulsePalette.text2 : PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading)
            }
        } header: {
            Text(String(localized: "Sur ce téléphone", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// Before the first read « Pas encore lu »; a table that could not be counted « — », never an invented zero.
    private func countRow(_ title: String, _ table: StoreTable) -> some View {
        LabeledContent(title, value: MyDataModel.countText(model.counts[table], hasRefreshed: model.hasRefreshed))
            .foregroundStyle(PulsePalette.text)
            .frame(minHeight: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(MyDataModel.countSpoken(model.counts[table], hasRefreshed: model.hasRefreshed))
    }

    // MARK: Export

    /// The format of the export started: only its button spins. ShareLink does not fire by itself: « Partager l'export » appears
    /// under the buttons once the file is ready.
    private enum ExportFormat {
        case json
        case csv
    }

    private var exportSection: some View {
        Section {
            Button {
                exporting = .json
                Task { await model.exportJSON() }
            } label: {
                exportLabel(String(localized: "Tout en JSON", bundle: .module), format: .json)
            }
            Button {
                exporting = .csv
                Task { await model.exportCSV() }
            } label: {
                exportLabel(String(localized: "Tout en CSV (zip)", bundle: .module), format: .csv)
            }
            if let url = model.shareURL {
                ShareLink(item: url) {
                    Label(String(localized: "Partager l'export", bundle: .module), systemImage: "square.and.arrow.up")
                        .foregroundStyle(PulsePalette.text)
                }
                .frame(minHeight: 44)
            }
        } header: {
            Text(String(localized: "Exporter", bundle: .module))
        } footer: {
            Text(ProfileText.photosExportNote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(model.isBusy)
        .listRowBackground(PulsePalette.surface)
    }

    private func exportLabel(_ title: String, format: ExportFormat) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(PulsePalette.text)
            Spacer(minLength: 8)
            if model.isBusy && exporting == format {
                ProgressView()
                    .accessibilityLabel(ProfileText.exportStarted)
            }
        }
        .frame(minHeight: 44)
    }

    // MARK: Delete

    private var eraseSection: some View {
        Section {
            Button(role: .destructive) {
                showsErase = true
            } label: {
                Text(String(localized: "Tout supprimer", bundle: .module))
                    .foregroundStyle(PulsePalette.bad)
                    .frame(minHeight: 44, alignment: .leading)
            }
        } header: {
            Text(String(localized: "Supprimer", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    // MARK: Links

    private var linksSection: some View {
        Section {
            if let url = environment.privacyPolicyURL {
                Link(destination: url) {
                    HStack {
                        Text(String(localized: "Politique de confidentialité", bundle: .module))
                            .foregroundStyle(PulsePalette.text)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.right")
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                }
            }
            NavigationLink {
                LicensesView()
            } label: {
                Text(String(localized: "Licences", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(minHeight: 44)
        } header: {
            Text(String(localized: "Liens", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    // MARK: Development tools

    private func developmentSection(_ dataDebug: @escaping () -> AnyView) -> some View {
        Section {
            NavigationLink {
                dataDebug()
            } label: {
                Text(String(localized: "Données (debug)", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(minHeight: 44)
        } header: {
            Text(String(localized: "Outils de développement", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

#if DEBUG
/// Prepares the preview environment then pushes the screen; `privacyPolicyURL` shows the policy row.
private struct MyDataPreviewHost: View {
    var privacyPolicyURL: URL?
    var withDebug = true
    @State private var environment: ProfileEnvironment?

    var body: some View {
        NavigationStack {
            if let environment {
                MyDataScreen(environment: environment, screens: screens) {}
            } else {
                ProgressView()
            }
        }
        .task {
            var environment = await ProfilePreviewSupport.environment()
            environment.privacyPolicyURL = privacyPolicyURL
            self.environment = environment
        }
        .preferredColorScheme(.light)
    }

    private var screens: ProfileAppScreens {
        var screens = ProfilePreviewSupport.screens
        if !withDebug { screens.dataDebug = nil }
        return screens
    }
}

#Preview("Mes données") {
    MyDataPreviewHost(privacyPolicyURL: URL(string: "https://example.com/confidentialite"))
}

#Preview("Mes données, très grand texte") {
    MyDataPreviewHost(privacyPolicyURL: URL(string: "https://example.com/confidentialite"))
        .dynamicTypeSize(.accessibility3)
}

#Preview("Mes données, Release") {
    MyDataPreviewHost(withDebug: false)
}
#endif
