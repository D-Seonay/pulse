import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// La carte « Âge de forme » de la vue Biométrie : le chiffre en grand, l'écart à l'âge civil et l'évolution sur trois mois ;
/// sans mesure, ce qu'il faut faire pour en avoir une. Toucher la carte ouvre le détail du calcul.
struct FitnessAgeCard: View {
    /// `nil` avant la première lecture.
    let reading: FitnessAgeReading?
    /// La dernière lecture (ou la demande d'accès) a échoué : la carte garde son dernier état et le dit.
    let failed: Bool
    let isAuthorizing: Bool
    /// Pour dater la dernière mesure (« 6 mesures, la dernière le 2 déc. »).
    let calendar: Calendar
    let today: Date
    let onAuthorize: () -> Void
    let onOpen: () -> Void

    var body: some View {
        if case .estimate(let estimate) = reading {
            Button(action: onOpen) {
                StatsChartCard(title: FitnessAgeText.title) {
                    FitnessAgeSummary(estimate: estimate, calendar: calendar, today: today)
                    failureNote
                    Label(FitnessAgeText.openDetail, systemImage: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .frame(minHeight: 44)
                    FitnessAgeDisclaimer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FitnessAgeText.spoken(estimate, calendar: calendar, today: today))
            .accessibilityHint(FitnessAgeText.openDetailHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(StatsIdentifiers.fitnessAgeCard)
        } else {
            StatsChartCard(title: FitnessAgeText.title) {
                emptyState
                failureNote
                FitnessAgeDisclaimer()
            }
            .accessibilityIdentifier(StatsIdentifiers.fitnessAgeCard)
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch reading {
        case .needsHealthAccess:
            // Apple Santé jamais demandé : la feuille d'iOS montrera tous les types lus, le bouton le dit.
            accessRequest(reason: FitnessAgeText.healthAccessReason, button: FitnessAgeText.connectHealth)
        case .needsAuthorization:
            accessRequest(reason: FitnessAgeText.authorizationReason, button: FitnessAgeText.authorize)
        case .noMeasurement:
            StatsEmptyNote(reason: "\(FitnessAgeText.noMeasurement) \(FitnessAgeText.watchHint)", heading: FitnessAgeText.emptyTitle)
            Text(FitnessAgeText.accessHint)
                .font(.caption)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        case .estimate:
            EmptyView()
        case nil:
            if !failed {
                ProgressView()
                    .accessibilityLabel(FitnessAgeText.loading)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
        }
    }

    @ViewBuilder
    private func accessRequest(reason: String, button: String) -> some View {
        StatsEmptyNote(reason: reason, heading: FitnessAgeText.emptyTitle)
        Button(button, action: onAuthorize)
            .buttonStyle(SecondaryButtonStyle())
            .disabled(isAuthorizing)
            .accessibilityIdentifier(StatsIdentifiers.fitnessAgeAuthorize)
    }

    @ViewBuilder private var failureNote: some View {
        if failed {
            Text(FitnessAgeText.failure)
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// « Repère d'entraînement, pas un avis médical. », en petit, au bas de la carte comme au bas du détail.
struct FitnessAgeDisclaimer: View {
    var body: some View {
        Text(FitnessAgeText.disclaimer)
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Le chiffre en grand et ses lignes : l'écart à l'âge civil (ou l'invitation à renseigner la date de naissance), l'évolution,
/// les mesures retenues et la réserve sur le sexe. Le chiffre ne se coupe jamais : il passe à la ligne aux très grandes tailles.
struct FitnessAgeSummary: View {
    let estimate: FitnessAgeEstimate
    let calendar: Calendar
    let today: Date
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(FitnessAgeText.age(estimate.age))
                .font(PulseFont.score(size: valueSize))
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(FitnessAgeText.details(estimate, calendar: calendar, today: today), id: \.self) { detail in
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
private func previewEstimate(_ years: Int, bound: FitnessAge.Bound? = nil, sex: Sex = .male, civil: Int? = 36, gap: Int? = -4,
                             change: Int? = -1) -> FitnessAgeReading {
    .estimate(FitnessAgeEstimate(age: FitnessAge(years: years, bound: bound), sex: sex, vo2Max: 44.8, measuredAt: .now,
                                 sampleCount: 13, chronologicalAge: civil, gap: gap, referenceVO2Max: 42.5, change: change))
}

private struct FitnessAgeCardPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: PulseMetrics.spacing) {
                ForEach(Array(readings.enumerated()), id: \.offset) { _, reading in
                    FitnessAgeCard(reading: reading, failed: false, isAuthorizing: false, calendar: .current, today: .now,
                                   onAuthorize: {}, onOpen: {})
                }
                FitnessAgeCard(reading: nil, failed: true, isAuthorizing: false, calendar: .current, today: .now, onAuthorize: {},
                               onOpen: {})
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
    }

    private var readings: [FitnessAgeReading?] {
        [previewEstimate(32), previewEstimate(24, sex: .unspecified, civil: nil, gap: nil, change: nil),
         previewEstimate(80, bound: .upper, civil: 60, gap: 20, change: nil), .needsHealthAccess, .needsAuthorization,
         .noMeasurement, nil]
    }
}

#Preview("Âge de forme, états") {
    FitnessAgeCardPreview()
}

#Preview("Âge de forme, accessibilité 5") {
    FitnessAgeCardPreview()
        .dynamicTypeSize(.accessibility5)
}
#endif
