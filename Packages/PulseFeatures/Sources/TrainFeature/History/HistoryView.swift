import PulseDesignSystem
import SwiftUI

/// L'historique (spec M4 §12) : les séances terminées et abandonnées par mois, séances Pulse et séances importées de Hevy mêlées ;
/// toucher une ligne ouvre son détail. En bas, « Supprimer toutes les séances importées de Hevy » annule un import raté.
/// À présenter dans la pile de l'onglet « Séance », qui ouvre le détail d'une séance.
public struct HistoryView: View {
    @State private var model: HistoryModel
    @State private var confirmsRemoval = false
    @State private var isRemoving = false
    @State private var errorMessage: String?

    /// Le modèle est gardé par l'écran : le premier reçu l'emporte, comme le veut `@State`.
    public init(model: HistoryModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        Group {
            if model.hasLoaded {
                list
            } else {
                ProgressView()
                    .accessibilityLabel(String(localized: "Chargement de l'historique", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(PulsePalette.background)
        .navigationTitle(String(localized: "Historique", bundle: .module))
        .pulseInlineTitle()
        .confirmationDialog(String(localized: "Supprimer les séances importées de Hevy ?", bundle: .module),
                            isPresented: $confirmsRemoval, titleVisibility: .visible) {
            Button(String(localized: "Tout supprimer", bundle: .module), role: .destructive) { Task { await removeImported() } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "Tes séances Pulse restent. Tes records sont recalculés.", bundle: .module))
        }
        .pulseAnnounceError(errorMessage ?? model.errorMessage)
        .task { await model.load() }
    }

    /// Une liste qu'on parcourt, pas qu'on édite : une carte de lignes par mois, comme les autres listes de l'onglet. Aucun
    /// geste propre à `List` n'y servait (ni glissement, ni menu, ni réordonnancement) ; le tirer pour rafraîchir reste. La
    /// pile reste paresseuse mois par mois : un long import Hevy ne charge pas toutes ses lignes d'un coup.
    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if let message = errorMessage ?? model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                if model.months.isEmpty, model.errorMessage == nil {
                    Text(String(localized: "Aucune séance pour l'instant. Tes séances terminées apparaîtront ici.", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
                ForEach(model.months) { month in
                    monthSection(month)
                }
                if model.hasImportedSessions {
                    removal
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.load() }
    }

    private func monthSection(_ month: HistoryMonth) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // « octobre 2026 » devient « Octobre 2026 » : l'en-tête de `List` passait en capitales, un titre de section non.
            PulseSectionHeader(month.title.localizedCapitalized)
            PulseListCard {
                ForEach(month.sessions) { line in
                    NavigationLink(value: TrainDestination.session(line.id)) {
                        HStack(spacing: PulseSpacing.md) {
                            HistoryRow(line: line, dateText: model.dateText(line.date), spokenDateText: model.spokenDateText(line.date))
                            RowChevron()
                        }
                        .pulseListRow()
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier(TrainIdentifiers.historyRowPrefix + line.id.uuidString)
                }
            }
        }
    }

    private var removal: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.sm) {
            Button(role: .destructive) { confirmsRemoval = true } label: {
                Text(String(localized: "Supprimer toutes les séances importées de Hevy", bundle: .module))
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(isRemoving)
            .accessibilityIdentifier(TrainIdentifiers.historyRemoveImported)
            Text(String(localized: "Pour annuler un import raté.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .padding(.top, PulseSpacing.sm)
    }

    private func removeImported() async {
        isRemoving = true
        defer { isRemoving = false }
        do {
            _ = try await model.removeImported()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu supprimer les séances importées.", bundle: .module)
        }
    }
}
