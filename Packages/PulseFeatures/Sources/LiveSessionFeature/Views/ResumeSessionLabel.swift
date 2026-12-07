import PulseDesignSystem
import PulseServices
import SwiftUI

/// Le contenu du bandeau « Reprendre la séance », pour ses deux formes : l'accessoire de la barre d'onglets (`expanded`, et
/// `inline` quand la barre est repliée) et le bandeau du haut d'avant iOS 26.1 (`card`). Hors repos : le titre, puis la durée et
/// l'avancement. Pendant un repos : un anneau, « Repos », la série suivante et le temps restant, que le système décompte seul
/// (`Text(timerInterval:)`). Ce qui s'affiche se décide dans `ResumeSessionSummary`. Les boutons restent à l'appelant.
public struct ResumeSessionLabel: View {
    public enum Style: Sendable {
        /// Deux lignes et « Reprendre », au-dessus de la barre d'onglets.
        case expanded
        /// Une ligne courte, dans la barre repliée : « Repos · 0:48 » ou le titre seul.
        case inline
        /// Deux lignes plus grandes, dans la carte du haut ; ses boutons sont dessous.
        case card
    }

    private let session: LiveSession
    private let style: Style

    public init(session: LiveSession, style: Style) {
        self.session = session
        self.style = style
    }

    public var body: some View {
        // Pendant un repos, l'anneau avance à la seconde et le bandeau quitte « Repos » à la fin ; sinon la durée change à la
        // minute. L'horloge ne touche qu'à cette vue : la séance, elle, ne change que quand une série est validée.
        let anchor = session.rest?.startedAt ?? session.startedAt
        TimelineView(.periodic(from: anchor, by: session.rest == nil ? 60 : 1)) { context in
            content(ResumeSessionSummary(session: session, now: context.date))
        }
    }

    /// Ce que VoiceOver lit après « Reprendre la séance », à l'instant où il le demande.
    public static func spokenValue(for session: LiveSession, now: Date = Date()) -> String {
        ResumeSessionSummary(session: session, now: now).spokenValue
    }

    @ViewBuilder
    private func content(_ summary: ResumeSessionSummary) -> some View {
        HStack(spacing: 10) {
            if let rest = summary.rest {
                ring(summary.restFraction)
                switch style {
                case .inline:
                    HStack(spacing: 4) {
                        Text(String(localized: "Repos", bundle: .module))
                        Text(verbatim: "·")
                        countdown(rest)
                    }
                    .font(titleFont)
                    .foregroundStyle(PulsePalette.text)
                    .lineLimit(1)
                    Spacer(minLength: 0)
                case .expanded, .card:
                    lines(title: String(localized: "Repos", bundle: .module), detail: summary.nextSetLine)
                    Spacer(minLength: 0)
                    countdown(rest)
                        .font(style == .card ? .title3.weight(.semibold) : .headline)
                        .foregroundStyle(PulsePalette.text)
                }
            } else {
                Image(systemName: "dumbbell.fill")
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
                lines(title: summary.title, detail: style == .inline ? nil : summary.detailText)
                Spacer(minLength: 0)
            }
            if style != .card, style == .inline || !summary.isResting {
                resumePill
            }
        }
        .accessibilityElement(children: .ignore)
    }

    private var titleFont: Font {
        style == .card ? .headline : .subheadline.weight(.semibold)
    }

    private func lines(title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: style == .card ? 2 : 0) {
            Text(title)
                .font(titleFont)
                .foregroundStyle(PulsePalette.text)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(style == .card ? .subheadline : .caption)
                    .monospacedDigit()
                    .foregroundStyle(PulsePalette.text2)
                    .lineLimit(style == .card ? 2 : 1)
            }
        }
        .layoutPriority(1)
    }

    /// Le temps restant, à chiffres de largeur fixe : le système le décompte, et `fixedSize` le garde entier quand le texte
    /// voisin se coupe.
    private func countdown(_ rest: LiveRest) -> some View {
        Text(timerInterval: rest.startedAt...rest.endsAt, pauseTime: nil, countsDown: true, showsHours: false)
            .monospacedDigit()
            .fixedSize()
    }

    /// Le petit anneau du repos, qui se vide avec lui.
    private func ring(_ fraction: Double) -> some View {
        let size: CGFloat = style == .card ? 30 : 24
        return Circle()
            .stroke(PulsePalette.surface2, lineWidth: 4)
            .overlay {
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(PulsePalette.text, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .pulseAnimation(.linear(duration: 1), value: fraction)
            }
            .padding(2)
            .frame(width: size, height: size)
    }

    /// « Reprendre », en pastille : tout le bandeau reprend la séance, la pastille le dit. Dans la barre repliée, elle cède sa
    /// place au texte quand la largeur manque.
    @ViewBuilder
    private var resumePill: some View {
        let pill = Text(String(localized: "Reprendre", bundle: .module))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PulsePalette.background)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(PulsePalette.text, in: Capsule())
        if style == .inline {
            ViewThatFits(in: .horizontal) {
                pill
                Color.clear.frame(width: 0, height: 0)
            }
        } else {
            pill
        }
    }
}

#if DEBUG
#Preview("Bandeau de séance, hors repos et en repos") {
    let now = Date()
    let rest = LiveRest(startedAt: now.addingTimeInterval(-42), endsAt: now.addingTimeInterval(48), exerciseID: UUID())
    let running = LiveSession(title: "Push", startedAt: now.addingTimeInterval(-720), lastActionAt: now)
    let resting = LiveSession(title: "Push", startedAt: now.addingTimeInterval(-720), lastActionAt: now, rest: rest)
    VStack(spacing: 16) {
        ResumeSessionLabel(session: running, style: .expanded)
        ResumeSessionLabel(session: resting, style: .expanded)
        ResumeSessionLabel(session: resting, style: .inline)
        ResumeSessionLabel(session: resting, style: .card)
    }
    .padding()
    .background(PulsePalette.background)
}
#endif
