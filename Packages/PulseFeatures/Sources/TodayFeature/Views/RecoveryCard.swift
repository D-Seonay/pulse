import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The halftone recovery slab, whose light follows the score: category, gauge, marker, the three night factors
/// (hidden if none is measured), the source of an estimated score and the « Pourquoi ce score ? » link; touching the slab
/// also opens the « Pourquoi » screen.
/// Before 4:00, it shows yesterday's score. `.needsCheckIn` is not a card: the Today tab then shows the check-in.
struct RecoveryCard: View {
    let score: TodayScore?
    let factors: [FactorDisplay]
    let marker: String?
    /// The marker as VoiceOver says it (« estimé », « en calibration, 9 nuits »).
    var spokenMarker: String?
    var onWhy: () -> Void = {}
    /// Without a score: the Apple Health read is in progress (indicator) or failed (message and way to retry).
    var isLoading = false
    var scoreFailed = false

    var body: some View {
        switch score {
        case .scored(let recovery):
            scoredCard(recovery)
        case .beforeDayStart(let yesterday):
            yesterdayCard(yesterday)
        case .needsCheckIn, nil:
            placeholderCard
        }
    }

    // MARK: - Today's score

    /// Touching the card opens « Pourquoi ». The gauge stays a separate text (the UI tests read it): VoiceOver finds the
    /// « Pourquoi ce score ? » action there.
    private func scoredCard(_ recovery: DailyRecovery) -> some View {
        OpalCard(heat: recovery.score) {
            VStack(spacing: PulseSpacing.lg) {
                CardHeader(title: String(localized: "Récupération", bundle: .module), category: recovery.category, marker: marker)
                // The gauge also says the category and the marker: the header pill is not read again.
                RecoveryGauge(score: recovery.score, category: recovery.category, style: .large,
                              accessibilityLabel: RecoveryCardText.gaugeLabel(recovery: recovery, marker: spokenMarker))
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier(TodayIdentifiers.score)
                    .accessibilityAction(named: Text(String(localized: "Pourquoi ce score ?", bundle: .module)), onWhy)
                if let note = RecoveryCardText.estimatedNote(for: recovery) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.opalMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .opalClearing()
                }
                if RecoveryCardText.showsFactors(factors) {
                    // The columns are not printed on the halftone, even with a good score (#169).
                    FactorColumns(factors: factors)
                        .opalClearing()
                }
                WhyLink(action: onWhy)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: PulseMetrics.radiusHero, style: .continuous))
        .onTapGesture(perform: onWhy)
    }

    // MARK: - Yesterday

    private func yesterdayCard(_ yesterday: DailyRecovery?) -> some View {
        OpalCard(heat: yesterday?.score) {
            VStack(spacing: PulseSpacing.lg) {
                CardHeader(title: String(localized: "Score d'hier", bundle: .module), category: yesterday?.category, marker: nil)
                RecoveryGauge(score: yesterday?.score, category: yesterday?.category, style: .large)
                    .frame(maxWidth: .infinity)
                Text(yesterday == nil ? Self.noYesterdayNote : Self.afterDayStartNote)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.opalMuted)
                    .multilineTextAlignment(.center)
                    .opalClearing()
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private static var afterDayStartNote: String {
        String(localized: "Le score du jour se calcule après 4 h", bundle: .module)
    }

    private static var noYesterdayNote: String {
        String(localized: "Pas de score hier. Le score du jour se calcule après 4 h", bundle: .module)
    }

    // MARK: - Before the first read

    /// The empty gauge, with what is happening: the read in progress, or the calculation failure and how to retry. Never a mute « — ».
    private var placeholderCard: some View {
        OpalCard {
            VStack(spacing: PulseSpacing.lg) {
                CardHeader(title: String(localized: "Récupération", bundle: .module), category: nil, marker: nil)
                RecoveryGauge(score: nil, category: nil, style: .large)
                    .frame(maxWidth: .infinity)
                placeholderStatus
            }
        }
    }

    @ViewBuilder
    private var placeholderStatus: some View {
        if isLoading {
            HStack(spacing: PulseSpacing.sm) {
                ProgressView()
                    .tint(PulsePalette.opalInk)
                Text(String(localized: "Lecture d'Apple Santé…", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.opalMuted)
                    .opalClearing()
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        } else if scoreFailed {
            Text(Self.failedNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.opalMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opalClearing()
                .frame(maxWidth: .infinity)
        }
    }

    private static var failedNote: String {
        String(localized: "Pulse n'a pas pu calculer ton score. Tire l'écran vers le bas pour réessayer.", bundle: .module)
    }
}

/// « Récupération » and the category pill; the pill moves under the title when the text grows.
private struct CardHeader: View {
    let title: String
    let category: RecoveryCategory?
    let marker: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: PulseSpacing.sm) {
                titleText
                Spacer(minLength: PulseSpacing.sm)
                badge
            }
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                titleText
                badge
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleText: some View {
        Text(title)
            .pulseEyebrow(PulsePalette.opalMuted)
            .accessibilityAddTraits(.isHeader)
            .opalClearing()
    }

    @ViewBuilder
    private var badge: some View {
        if let category {
            // The card's gauge already says the category and the marker.
            CategoryBadge(category: category, marker: marker, onOpal: true)
                .accessibilityHidden(true)
        }
    }
}

/// « Pourquoi ce score ? » at the bottom of the slab: the whole slab opens on touch, this link shows it and gives a clear target.
private struct WhyLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PulseSpacing.sm) {
                Text(String(localized: "Pourquoi ce score ?", bundle: .module))
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: PulseSpacing.sm)
                Image(systemName: "arrow.right")
                    .font(.footnote.weight(.bold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(PulsePalette.opalInk)
            .frame(maxWidth: .infinity, minHeight: PulseMetrics.minTapTarget)
            .overlay(alignment: .top) { PulsePalette.opalLine.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// Sleep, variability, resting heart rate: side by side, stacked from large text sizes (xxLarge): three columns no
/// longer fit without truncating « Variabilité ».
private struct FactorColumns: View {
    let factors: [FactorDisplay]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PulseSpacing.sm))
        layout {
            ForEach(factors, id: \.factor) { factor in
                column(factor)
            }
        }
    }

    private func column(_ factor: FactorDisplay) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
            Text(factor.title)
                .pulseEyebrow(PulsePalette.opalMuted)
                .fixedSize(horizontal: false, vertical: true)
            Text(factor.value)
                .font(PulseFont.value(.title2, weight: .regular))
                .foregroundStyle(factor.isMissing ? PulsePalette.opalMuted : PulsePalette.opalInk)
            Text(factor.detail)
                .font(.caption)
                .foregroundStyle(PulsePalette.opalMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(factor.accessibilityLabel)
    }
}
