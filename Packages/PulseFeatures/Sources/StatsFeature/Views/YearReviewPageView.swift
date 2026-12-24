import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A page of the year review, in the « Argentique » direction: the mono label, the big thin figures and their small unit,
/// the dot halftone, and the signal color at most once. The page scrolls if enlarged text does not fit; for VoiceOver, it
/// is a single element that says its figures. In the review screen, its pieces enter one after the other and its figures
/// count up when you reach it (`YearReveal`).
struct YearReviewPageView: View {
    /// The cap of the big figures: at most 1.3 times their default size, so the page fits at large text sizes
    /// (beyond that, the figure shrinks further down to half rather than being cut).
    static let maxFigureScale: CGFloat = 1.3

    let page: YearReviewPage
    let review: YearReview
    let calendar: Calendar
    /// The scale of the big figures, in percent: 100 at the default text size, then like `.largeTitle`. The figures
    /// of `figureText` and `ValueUnitText` are set in an attributed text, where `pulseScoreFont` does not apply.
    @ScaledMetric(relativeTo: .largeTitle) private var figureScalePercent: CGFloat = 100

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(YearReviewText.eyebrow(page, year: review.year))
                        .pulseEyebrow(PulsePalette.text2)
                        .yearReveal(0)
                        .padding(.bottom, 20)
                    // The content at a third of the free space: neither stuck to the label nor lost in the middle.
                    Spacer(minLength: 0)
                    content
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PulseSpacing.xl)
                .padding(.vertical, PulseSpacing.lg)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(YearReviewText.spoken(page, review: review, calendar: calendar))
        .accessibilityIdentifier(StatsIdentifiers.yearReviewPage)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .intro: intro
        case .volume: volume
        case .regularity: regularity
        case .records: records
        case .muscles: muscles
        case .body: bodyPage(review.body)
        case .closing: closing
        }
    }

    // MARK: Pages

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The year tightens as it arrives: the figures start spaced out and come together.
            YearReveal(order: 1, duration: 1.4) { progress in
                Text(YearReviewText.year(review.year))
                    .pulseScoreFont(size: 132)
                    .tracking(-4 + 36 * (1 - progress))
                    .foregroundStyle(PulsePalette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            Text(YearReviewText.capitalizedPeriod(review, calendar: calendar))
                .font(.title3)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .yearReveal(2)
            // The hairline is drawn from left to right.
            YearReveal(order: 3) { progress in
                rule.scaleEffect(x: progress, anchor: .leading)
            }
            .padding(.vertical, 32)
            VStack(alignment: .leading, spacing: PulseSpacing.xl) {
                figure(YearReviewText.Line(value: "\(review.sessions)", label: YearReviewText.sessionsWord(review.sessions)),
                       size: 72, unitInline: true, order: 4)
                figure(YearReviewText.Line(value: YearReviewText.hours(minutes: review.minutes),
                                           label: String(localized: "d'entraînement", bundle: .module)), size: 72, unitInline: true,
                       order: 5)
            }
        }
    }

    private var volume: some View {
        VStack(alignment: .leading, spacing: 32) {
            lead(String(localized: "Ce que tu as déplacé cette année.", bundle: .module))
                .yearReveal(1)
            ForEach(Array(YearReviewText.volumeLines(review).enumerated()), id: \.offset) { index, line in
                figure(line, size: 64, order: 2 + index)
            }
        }
    }

    private var regularity: some View {
        let regularity = review.regularity
        return VStack(alignment: .leading, spacing: 28) {
            if let streak = regularity.bestStreak {
                VStack(alignment: .leading, spacing: 6) {
                    YearReveal(order: 1, duration: YearRevealTiming.countDuration) { progress in
                        figureText(YearCountUp.partial(YearReviewText.weeks(streak.weeks), progress: progress), size: 88)
                    }
                    let range = YearReviewText.streakRange(streak, review: review, calendar: calendar)
                    Text(String(localized: "Ton record d'affilée, \(range).", bundle: .module))
                        .font(.body)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .yearReveal(2)
                }
            } else {
                let days = YearReviewText.Line(value: "\(regularity.trainedDays)",
                                               label: String(localized: "jours entraînés", bundle: .module))
                figure(days, size: 88, order: 1)
            }
            // The grid fills week after week, from January to December.
            YearReveal(order: 3, duration: 1.8) { progress in
                YearGridBlock(review: review, calendar: calendar, reveal: progress)
            }
            VStack(alignment: .leading, spacing: 14) {
                if let month = regularity.bestMonth {
                    let name = YearReviewText.capitalized(YearReviewText.month(month.month, calendar: calendar))
                    fact(title: String(localized: "Ton mois le plus régulier", bundle: .module),
                         value: "\(name) · \(YearReviewText.trainedDays(month.trainedDays))")
                        .yearReveal(5)
                }
                if regularity.bestStreak != nil {
                    fact(title: String(localized: "Sur l'année", bundle: .module),
                         value: YearReviewText.trainedDays(regularity.trainedDays))
                        .yearReveal(6)
                }
            }
        }
    }

    // MARK: Pieces

    /// The size of a big figure of `size` points at the default text size: it follows Dynamic Type, capped at `maxFigureScale`.
    func figureSize(_ size: CGFloat) -> CGFloat {
        size * min(figureScalePercent / 100, Self.maxFigureScale)
    }

    var rule: some View {
        Rectangle().fill(PulsePalette.line).frame(height: 1)
    }

    func lead(_ text: String) -> some View {
        Text(text)
            .font(PulseFont.title(.title2, weight: .semibold))
            .foregroundStyle(PulsePalette.text)
            .fixedSize(horizontal: false, vertical: true)
    }

    func fact(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xs) {
            Text(title)
                .pulseEyebrow(PulsePalette.text2)
            Text(value)
                .font(.body.weight(.medium))
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A big figure and what it counts: « 412,3 t » in large type (unit small), « soulevées » as a label below. With `unitInline`,
    /// the word follows the number on the line (« 142 séances »). With `order`, it enters at that rank and the number counts up
    /// from zero.
    @ViewBuilder
    func figure(_ line: YearReviewText.Line, size: CGFloat, unitInline: Bool = false, order: Int? = nil) -> some View {
        if let order {
            YearReveal(order: order, duration: YearRevealTiming.countDuration) { progress in
                figureBody(line, value: YearCountUp.partial(line.value, progress: progress), size: size, unitInline: unitInline)
            }
        } else {
            figureBody(line, value: line.value, size: size, unitInline: unitInline)
        }
    }

    private func figureBody(_ line: YearReviewText.Line, value: String, size: CGFloat, unitInline: Bool) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xs) {
            if unitInline {
                ValueUnitText.text(parts: ValueUnitText.parts(value) + [ValueUnitText.Part(text: line.label, isUnit: true)],
                                   size: figureSize(size), unitFont: .title3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                figureText(value, size: size)
                Text(line.label)
                    .pulseEyebrow(PulsePalette.text2)
            }
        }
    }

    /// A figure already written with its unit (« 12 semaines », « 412,3 t »): the number big and thin, the unit small. `size` is
    /// the default size: it follows Dynamic Type (`figureSize`).
    func figureText(_ value: String, size: CGFloat, numberColor: Color = PulsePalette.text) -> some View {
        let numberFont = PulseFont.score(size: figureSize(size))
        var result = AttributedString()
        for (index, part) in ValueUnitText.parts(value).enumerated() {
            if index > 0 {
                var space = AttributedString("\u{00A0}")
                space.font = .title3
                result.append(space)
            }
            var run = AttributedString(part.text)
            run.font = part.isUnit ? .title3 : numberFont
            run.foregroundColor = part.isUnit ? PulsePalette.text2 : numberColor
            result.append(run)
        }
        return Text(result)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The year grid and its month marks under the columns: on a long year, the start of each quarter (« janv. », « avr. »,
/// « juil. », « oct. ») under the week where it falls; on a short year, the first month covered and December at both ends.
private struct YearGridBlock: View {
    let review: YearReview
    let calendar: Calendar
    var reveal: Double = 1

    var body: some View {
        let weeks = review.regularity.weeks
        VStack(alignment: .leading, spacing: PulseSpacing.sm) {
            YearDotGrid(weeks: YearReviewText.gridLevels(review), highlighted: YearReviewText.streakColumns(review.regularity),
                        reveal: reveal)
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if weeks.count < YearReviewText.quarterMarksMinimumWeeks {
                    HStack {
                        Text(YearReviewText.shortMonth(review.start, calendar: calendar))
                        Spacer(minLength: PulseSpacing.xs)
                        Text(YearReviewText.shortMonth(lastDay, calendar: calendar))
                    }
                    .fixedSize(horizontal: weeks.count < 10, vertical: false)
                } else {
                    quarterMarks(columns: weeks.count)
                }
            }
            .font(.system(.caption2, design: .monospaced, weight: .medium))
            .textCase(.uppercase)
            .foregroundStyle(PulsePalette.muted)
            .lineLimit(1)
            .frame(maxWidth: CGFloat(max(weeks.count, 1)) * YearDotGrid.maxPitch, alignment: .leading)
            .accessibilityHidden(true)
        }
    }

    /// Each mark starts at the column of its week, at the same pitch as the grid (the width shared between the columns, at most
    /// `maxPitch`). The hidden text gives the line height, at any text size.
    private func quarterMarks(columns: Int) -> some View {
        let marks = YearReviewText.quarterMarks(review.regularity.weeks, year: review.year, calendar: calendar)
        return Text(verbatim: "0")
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    let pitch = min(proxy.size.width / CGFloat(max(columns, 1)), YearDotGrid.maxPitch)
                    ForEach(marks, id: \.column) { mark in
                        Text(mark.label)
                            .fixedSize()
                            .offset(x: pitch * CGFloat(mark.column))
                    }
                }
            }
    }

    /// December 31: the grid goes up to the week that contains it.
    private var lastDay: Date {
        let components = DateComponents(year: review.year, month: 12, day: 31)
        return calendar.date(from: components) ?? review.end
    }
}

/// The mark: PULSE in spaced mono capitals, preceded by an ink dot, as on the share cards.
struct YearWordmark: View {
    /// The dot grows with the word, in `.caption` like it.
    @ScaledMetric(relativeTo: .caption) private var dotSize: CGFloat = 6

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(PulsePalette.ink).frame(width: dotSize, height: dotSize)
            Text(verbatim: "PULSE")
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .tracking(3)
                .foregroundStyle(PulsePalette.ink)
        }
        .accessibilityHidden(true)
    }
}
