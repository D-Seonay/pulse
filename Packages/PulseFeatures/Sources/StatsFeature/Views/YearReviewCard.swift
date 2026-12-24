import PulseDesignSystem
import PulseServices
import SwiftUI

/// The « Ton année 2026 » card at the top of Stats, in December and January: a dark print like the review it opens,
/// the number of sessions on one line, a chevron.
struct YearReviewCard: View {
    let summary: YearReviewSummary
    let calendar: Calendar
    let action: () -> Void

    var body: some View {
        Button {
            PulseHaptics.selection()
            action()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(PulsePalette.gold).frame(width: 6, height: 6)
                        Text(String(localized: "Ton année avec Pulse", bundle: .module))
                            .pulseEyebrow(PulsePalette.text2)
                    }
                    Text(YearReviewText.title(year: summary.year))
                        .font(PulseFont.title(.title2, weight: .semibold))
                        .foregroundStyle(PulsePalette.text)
                    Text(YearReviewText.teaser(summary, calendar: calendar))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityHidden(true)
            }
            .padding(PulseMetrics.spacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { background }
            .clipShape(shape)
            .overlay(shape.strokeBorder(PulsePalette.line))
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        // Always dark, like the review: the card is a foretaste of it, in light as in dark.
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Ouvre le bilan de ton année, page par page", bundle: .module))
        .accessibilityIdentifier(StatsIdentifiers.yearReviewCard)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous)
    }

    private var background: some View {
        ZStack {
            PulsePalette.background
            HalftoneField(spacing: 5, color: PulsePalette.ink.opacity(0.22)) { point in
                0.95 * Halftone.glow(at: point, center: CGPoint(x: 0.95, y: 0.2), spread: 0.3)
            }
        }
    }
}

/// The « Ton année 2026 » row of the Profile, all year once the session threshold is passed: it opens the same review.
public struct YearReviewRow: View {
    private let summary: YearReviewSummary
    private let calendar: Calendar
    private let action: () -> Void

    public init(summary: YearReviewSummary, calendar: Calendar, action: @escaping () -> Void) {
        self.summary = summary
        self.calendar = calendar
        self.action = action
    }

    public var body: some View {
        Button {
            PulseHaptics.selection()
            action()
        } label: {
            PulseRow(systemImage: "sparkles.rectangle.stack", title: YearReviewText.title(year: summary.year),
                     detail: YearReviewText.teaser(summary, calendar: calendar))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint(String(localized: "Ouvre le bilan de ton année, page par page", bundle: .module))
        .accessibilityIdentifier(StatsIdentifiers.yearReviewRow)
    }
}
