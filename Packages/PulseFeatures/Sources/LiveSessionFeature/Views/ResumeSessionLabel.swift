import PulseDesignSystem
import PulseServices
import SwiftUI

/// The content of the « Reprendre la séance » banner, for its two forms: the tab bar accessory (`expanded`, and
/// `inline` when the bar is collapsed) and the top banner before iOS 26.1 (`card`). Outside a rest: the title, then the duration and
/// the progress. During a rest: a ring, « Repos », the next set and the time left, which the system counts down alone
/// (`Text(timerInterval:)`). What is shown is decided in `ResumeSessionSummary`. The buttons are left to the caller.
public struct ResumeSessionLabel: View {
    public enum Style: Sendable {
        /// Two lines and « Reprendre », above the tab bar.
        case expanded
        /// One short line, in the collapsed bar: « Repos · 0:48 » or the title alone.
        case inline
        /// Two larger lines, in the top card; its buttons are below.
        case card
    }

    private let session: LiveSession
    private let style: Style

    public init(session: LiveSession, style: Style) {
        self.session = session
        self.style = style
    }

    public var body: some View {
        // During a rest, the ring advances every second and the banner leaves « Repos » at the end; otherwise (finished rest
        // included) the duration changes every minute. The clock touches only this view: the session changes only when a set is validated.
        TimelineView(ResumeSessionSchedule(session: session)) { context in
            content(ResumeSessionSummary(session: session, now: context.date))
        }
    }

    /// What VoiceOver reads after « Reprendre la séance », at the moment it asks.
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

    /// The time left, in fixed-width digits: the system counts it down, and `fixedSize` keeps it whole when the
    /// neighboring text is cut.
    private func countdown(_ rest: LiveRest) -> some View {
        Text(timerInterval: rest.startedAt...rest.endsAt, pauseTime: nil, countsDown: true, showsHours: false)
            .monospacedDigit()
            .fixedSize()
    }

    /// The small rest ring, which empties with it.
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

    /// « Reprendre », as a capsule: the whole banner resumes the session, the capsule says so. In the collapsed bar, it gives up its
    /// place to the text when width is short.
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
#Preview("Session banner, outside rest and during rest") {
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
