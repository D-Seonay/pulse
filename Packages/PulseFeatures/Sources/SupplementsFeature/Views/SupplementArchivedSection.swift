import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// « Archivés »: the archived supplements, at the bottom of the Supplements screen, each with « Désarchiver » that puts it
/// back in the list and reschedules its reminders. The screen only shows it if there is at least one archived supplement.
struct SupplementArchivedSection: View {
    let model: SupplementsModel
    /// The supplement being unarchived: a second tap waits for the first.
    @State private var restoring: UUID?

    var body: some View {
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Archivés", bundle: .module))
            ForEach(model.overview.archived) { supplement in
                PulseRow(systemImage: "archivebox", title: supplement.name, detail: SupplementText.dose(of: supplement)) {
                    Button(String(localized: "Désarchiver", bundle: .module)) { restore(supplement) }
                        .buttonStyle(PillButtonStyle())
                        .disabled(restoring != nil)
                        .accessibilityLabel(String(localized: "Désarchiver \(supplement.name)", bundle: .module))
                        .accessibilityIdentifier(SupplementsIdentifiers.unarchive(supplement.name))
                }
                .accessibilityElement(children: .contain)
            }
        }
    }

    private func restore(_ supplement: Supplement) {
        guard restoring == nil else { return }
        restoring = supplement.id
        Task {
            await model.unarchive(supplement)
            restoring = nil
        }
    }
}
