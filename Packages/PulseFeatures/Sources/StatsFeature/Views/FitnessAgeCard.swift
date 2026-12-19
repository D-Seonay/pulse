import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// La carte « Âge de forme », en haut de la vue Biométrie : le chiffre en grand et l'écart à l'âge civil, une rangée de points
/// de 20 à 80 ans (pleins jusqu'à l'âge de forme, l'âge réel en anneau), sa légende, puis les réserves qui changent la lecture
/// du chiffre. L'évolution et le nombre de mesures sont dans le détail, que toute la carte ouvre ; VoiceOver les dit ici.
/// Sans mesure, ce qu'il faut faire pour en avoir une.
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
    /// « Réessayer » sous l'échec d'une carte sans chiffre à montrer (#291).
    var onRetry: () -> Void = {}

    var body: some View {
        if case .estimate(let estimate) = reading {
            Button(action: onOpen) {
                StatsChartCard(title: FitnessAgeText.title, showsChevron: true) {
                    FitnessAgeScaleSummary(estimate: estimate, calendar: calendar, today: today)
                    failureNote
                    // Sous les puces de période de Stats, que le chiffre ne suit pas.
                    StatsNote(text: FitnessAgeText.periodNote)
                    FitnessAgeDisclaimer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FitnessAgeText.spoken(estimate, calendar: calendar, today: today) + " " + FitnessAgeText.periodNote)
            .accessibilityHint(FitnessAgeText.openDetailHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(StatsIdentifiers.fitnessAgeCard)
        } else {
            StatsChartCard(title: FitnessAgeText.title) {
                emptyState
                failureNote
                if failed {
                    Button(String(localized: "Réessayer", bundle: .module), action: onRetry)
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(isAuthorizing)
                }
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

/// Le cœur de la carte : le chiffre et l'écart, la rangée de points et ses repères, la légende, les réserves.
struct FitnessAgeScaleSummary: View {
    let estimate: FitnessAgeEstimate
    let calendar: Calendar
    let today: Date
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 44
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 9
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headline
            DotScale(dots: FitnessAgeScale.dots(estimate), labels: FitnessAgeScale.labels)
            legend
            ForEach(FitnessAgeText.reserves(estimate, calendar: calendar, today: today), id: \.self) { reserve in
                Text(reserve)
                    .font(.caption)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(StatsInk.zone, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Le chiffre, son unité en petit et, à leur droite, l'écart sur deux lignes ; l'écart passe sous le chiffre aux très
    /// grandes tailles. Sans date de naissance, l'invitation à la renseigner prend la place de l'écart, sous le chiffre.
    @ViewBuilder private var headline: some View {
        let lines = FitnessAgeText.gapLines(estimate)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 14))
        layout {
            ageText
                .fixedSize(horizontal: false, vertical: true)
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines, id: \.self) { line in
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        if estimate.chronologicalAge == nil {
            Text(FitnessAgeText.birthDateInvite)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// « 32 » en grand chiffre fin et « ans » en petit, sur la même ligne de base (`ValueUnitText`, comme les tuiles de Stats).
    private var ageText: Text {
        let parts = FitnessAgeText.ageParts(estimate.age)
        return ValueUnitText.text(number: parts.number, unit: parts.unit, size: valueSize)
    }

    /// « ● Âge de forme » et « ○ Ton âge, 36 ans », sur une ligne tant qu'elles tiennent. Sans anneau sur l'échelle (pas de date
    /// de naissance, âge hors de 20 à 80 ans), seule la première.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { legendEntries }
            VStack(alignment: .leading, spacing: 6) { legendEntries }
        }
    }

    @ViewBuilder private var legendEntries: some View {
        legendEntry(FitnessAgeText.title) { Circle().fill(PulsePalette.ink) }
        if let years = FitnessAgeScale.ownAge(estimate) {
            legendEntry(FitnessAgeText.ownAgeLegend(years: years)) { Circle().strokeBorder(PulsePalette.ink, lineWidth: 1.5) }
        }
    }

    private func legendEntry(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark().frame(width: swatch, height: swatch)
            Text(text)
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Le chiffre en grand et ses lignes, pour le détail : l'écart à l'âge civil (ou l'invitation à renseigner la date de
/// naissance), l'évolution, les mesures retenues et la réserve sur le sexe. Le chiffre ne se coupe jamais : il passe à la ligne
/// aux très grandes tailles.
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
        [previewEstimate(32), previewEstimate(40, gap: 4), previewEstimate(36, gap: 0),
         previewEstimate(24, sex: .unspecified, civil: nil, gap: nil, change: nil),
         previewEstimate(20, bound: .lower, civil: 17, gap: nil),
         previewEstimate(80, bound: .upper, civil: 60, gap: 20, change: nil), .needsHealthAccess, .needsAuthorization,
         .noMeasurement, nil]
    }
}

#Preview("Âge de forme, états") {
    FitnessAgeCardPreview()
}

#Preview("Âge de forme, sombre") {
    FitnessAgeCardPreview()
        .preferredColorScheme(.dark)
}

#Preview("Âge de forme, accessibilité 5") {
    FitnessAgeCardPreview()
        .dynamicTypeSize(.accessibility5)
}
#endif
