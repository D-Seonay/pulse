import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The card of a strength session: title, « Ajustée » or « Prévue » badge, mini muscle map and summary,
/// « Pourquoi ? » and « Rétablir la séance d'origine » side by side. « Démarrer » is not in the card: the Today tab docks it at the
/// bottom of the screen, under the thumb (`TodayView`).
struct StrengthSessionCard: View {
    let card: StrengthCard
    let onWhy: () -> Void
    let onOrigin: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        SessionCardHeader(title: card.title, badge: card.badge)
        if let note = card.blockNote {
            Text(note)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(TodayIdentifiers.sessionBlockNote)
        }
        SessionOverview(summary: card.summary)
        if card.showsWhy || card.originButton != nil {
            secondaryButtons
        }
    }

    /// Side by side, stacked at accessibility sizes.
    private var secondaryButtons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if card.showsWhy {
                Button(String(localized: "Pourquoi ?", bundle: .module), action: onWhy)
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier(TodayIdentifiers.sessionWhy)
            }
            if let origin = card.originButton {
                Button(origin, action: onOrigin)
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier(TodayIdentifiers.sessionOrigin)
            }
        }
    }
}

/// « Séance du jour », the session title (preceded by a runner on a run day) and, if any, the badge.
struct SessionCardHeader: View {
    let title: String
    var badge: StrengthCard.Badge?
    var runIcon = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The title and the badge side by side, stacked at accessibility sizes.
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Séance du jour", bundle: .module))
                    .pulseEyebrow()
                HStack(spacing: 10) {
                    if runIcon {
                        Image(systemName: "figure.run")
                            .font(.title2)
                            .foregroundStyle(PulsePalette.run)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(TodayIdentifiers.sessionTitle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let badge {
                SessionBadge(badge: badge)
            }
        }
    }
}

/// « Ajustée » and « Décharge » in the accent color, « Prévue » in neutral; the word is always written.
private struct SessionBadge: View {
    let badge: StrengthCard.Badge
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Label {
            Text(text)
        } icon: {
            switch badge {
            case .adjusted: Image(systemName: "sparkles")
            case .deload: Image(systemName: "arrow.down.right")
            case .planned: EmptyView()
            }
        }
        .labelStyle(.titleAndIcon)
        .font(.system(.caption, weight: .semibold))
        .foregroundStyle(badge == .planned ? PulsePalette.text2 : Color(palette.accent))
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
        .padding(.horizontal, 10)
        .frame(minHeight: 24)
        .background(badge == .planned ? PulsePalette.surface2 : palette.soft, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var text: String {
        switch badge {
        case .adjusted: String(localized: "Ajustée", bundle: .module)
        case .planned: String(localized: "Prévue", bundle: .module)
        case .deload: String(localized: "Décharge", bundle: .module)
        }
    }
}

/// Mini muscle map, sets, duration, maximum RPE and three main muscles; stacked at accessibility sizes. A mixed day has no
/// muscle map: its steps, duration and run distance stand alone.
/// VoiceOver reads a single sentence (`SessionSummary.spokenText`): the map and the visible lists are mute.
private struct SessionOverview: View {
    let summary: SessionSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            if summary.mixedStepCount == nil {
                MuscleMapView(levels: MuscleIntensity.levels(weights: summary.muscleWeights), label: musclesLabel, height: 110)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(summary.statsText)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(PulsePalette.text)
                if !summary.topMuscles.isEmpty {
                    Text(summary.topMuscles.map(\.localizedName).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.spokenText)
    }

    /// The muscle map says each muscle and its intensity; the container's sentence hides it, it stays correct if it is taken out.
    private var musclesLabel: String {
        MuscleMapSummary.text(levels: MuscleIntensity.byMuscle(weights: summary.muscleWeights))
    }

}

#if DEBUG
#Preview("Session, accessibility 3") {
    ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            StrengthSessionCard(card: StrengthCard(
                title: "Push", badge: .adjusted,
                summary: SessionSummary(setCount: 19, estimatedMinutes: 55, maxRPE: 7.5, topMuscles: [.chest, .triceps, .frontDelts],
                                        muscleWeights: [.chest: 10, .triceps: 6, .frontDelts: 4]),
                showsWhy: true, originButton: "Rétablir la séance d'origine", startButton: "Démarrer la séance"),
                                onWhy: {}, onOrigin: {})
        }
        .padding()
    }
    .background(PulsePalette.background)
    .dynamicTypeSize(.accessibility3)
}
#endif
