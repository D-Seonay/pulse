import PulseDesignSystem
import SwiftUI
import TrainFeature

/// « Importer » in My Data, next to the export: the same Hevy import flow as the Session tab.
struct HevyImportSection: View {
    let train: TrainEnvironment

    var body: some View {
        Section {
            NavigationLink {
                HevyImportDestination(train: train)
            } label: {
                Label(String(localized: "Importer depuis Hevy", bundle: .module), systemImage: "square.and.arrow.down")
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier(ProfileIdentifiers.hevyImport)
        } header: {
            Text(String(localized: "Importer", bundle: .module))
        } footer: {
            Text(String(localized: "Ton historique de séances, depuis un export CSV de Hevy.", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// The import flow, which returns to My Data once finished.
private struct HevyImportDestination: View {
    let train: TrainEnvironment
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HevyImportFlow(model: HevyImportModel(environment: train), onFinish: { dismiss() })
    }
}
