import PulseDesignSystem
import SwiftUI

/// The history (spec M4 §12): finished and abandoned sessions by month, Pulse sessions and sessions imported from Hevy mixed together;
/// tapping a row opens its detail. At the bottom, « Supprimer toutes les séances importées de Hevy » undoes a failed import.
/// To present in the stack of the « Séance » tab, which opens a session detail screen.
public struct HistoryView: View {
    @State private var model: HistoryModel
    @State private var confirmsRemoval = false
    @State private var isRemoving = false
    @State private var errorMessage: String?

    /// The screen keeps the model: the first one received wins, as `@State` works.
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

    /// A list to browse, not to edit: one card of rows per month, like the other lists of the tab. No gesture specific to `List` was used
    /// here (no swipe, no menu, no reordering); pull to refresh stays. The stack stays lazy month by month: a long Hevy import does not
    /// load all its rows at once.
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
            // « octobre 2026 » becomes « Octobre 2026 »: the `List` header was set in capitals, a section title is not.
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
