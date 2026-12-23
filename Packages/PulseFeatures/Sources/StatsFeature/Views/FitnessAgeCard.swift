import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// The « Âge de forme » card, at the top of the Biometry view: the big number and the gap to the actual age, a row of dots
/// from 20 to 80 years (filled up to the fitness age, the real age as a ring), its legend, then the caveats that change how
/// the number reads. The trend and the number of measurements are in the detail, which the whole card opens; VoiceOver says them here.
/// With no measurement, what to do to get one.
struct FitnessAgeCard: View {
    /// `nil` before the first reading.
    let reading: FitnessAgeReading?
    /// The last reading (or the access request) failed: the card keeps its last state and says so.
    let failed: Bool
    let isAuthorizing: Bool
    /// To date the last measurement (« 6 mesures, la dernière le 2 déc. »).
    let calendar: Calendar
    let today: Date
    let onAuthorize: () -> Void
    let onOpen: () -> Void
    /// « Réessayer » under the failure of a card with no number to show (#291).
    var onRetry: () -> Void = {}

    var body: some View {
        if case .estimate(let estimate) = reading {
            Button(action: onOpen) {
                StatsChartCard(title: FitnessAgeText.title, showsChevron: true) {
                    FitnessAgeScaleSummary(estimate: estimate, calendar: calendar, today: today)
                    failureNote
                    // Under the Stats period chips, which the number does not follow.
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
            // Apple Health never requested: the iOS sheet will show all the types read, the button says so.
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

/// « Repère d'entraînement, pas un avis médical. », small, at the bottom of the card as at the bottom of the detail screen.
struct FitnessAgeDisclaimer: View {
    var body: some View {
        Text(FitnessAgeText.disclaimer)
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The core of the card: the number and the gap, the row of dots and its markers, the legend, the caveats.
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

    /// The number, its unit in small type and, to their right, the gap on two lines; the gap goes under the number at very
    /// large sizes. With no birth date, the invitation to enter it takes the place of the gap, under the number.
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

    /// « 32 » in a large thin figure and « ans » in small type, on the same baseline (`ValueUnitText`, like the Stats tiles).
    private var ageText: Text {
        let parts = FitnessAgeText.ageParts(estimate.age)
        return ValueUnitText.text(number: parts.number, unit: parts.unit, size: valueSize)
    }

    /// « ● Âge de forme » and « ○ Ton âge, 36 ans », on one line as long as they fit. With no ring on the scale (no birth date,
    /// age outside 20 to 80), only the first.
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

/// The big number and its lines, for the detail: the gap to the actual age (or the invitation to enter the birth date),
/// the trend, the measurements used and the caveat about sex. The number is never cut: it wraps to the next line
/// at very large sizes.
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
