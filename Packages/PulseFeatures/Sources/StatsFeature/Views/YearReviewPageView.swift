import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Une page du bilan de l'année, dans la direction « Argentique » : l'étiquette mono, les grands chiffres fins et leur unité en
/// petit, la trame de points, et la couleur du signal une fois au plus. La page défile si le texte agrandi ne tient pas ; pour
/// VoiceOver, elle est un seul élément qui dit ses chiffres. Dans l'écran du bilan, ses morceaux entrent l'un après l'autre et
/// ses chiffres montent quand on y arrive (`YearReveal`).
struct YearReviewPageView: View {
    /// Le plafond des grands chiffres : au plus 1,3 fois leur taille par défaut, pour que la page tienne aux grandes tailles de
    /// texte (au-delà, le chiffre rétrécit encore jusqu'à moitié plutôt que de se couper).
    static let maxFigureScale: CGFloat = 1.3

    let page: YearReviewPage
    let review: YearReview
    let calendar: Calendar
    /// L'échelle des grands chiffres, en pour cent : 100 à la taille de texte par défaut, puis comme `.largeTitle`. Les chiffres
    /// de `figureText` et de `ValueUnitText` sont posés dans un texte attribué, où `pulseScoreFont` ne s'applique pas.
    @ScaledMetric(relativeTo: .largeTitle) private var figureScalePercent: CGFloat = 100

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(YearReviewText.eyebrow(page, year: review.year))
                        .pulseEyebrow(PulsePalette.text2)
                        .yearReveal(0)
                        .padding(.bottom, 20)
                    // Le contenu au tiers de la place libre : ni collé à l'étiquette, ni perdu au milieu.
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
            // L'année se resserre en arrivant : les chiffres partent espacés et se rejoignent.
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
            // Le filet se trace de gauche à droite.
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
            // La grille se remplit semaine après semaine, de janvier à décembre.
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

    // MARK: Pièces

    /// La taille d'un grand chiffre de `size` points à la taille de texte par défaut : elle suit Dynamic Type, plafonnée à
    /// `maxFigureScale`.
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

    /// Un grand chiffre et ce qu'il compte : « 412,3 t » en grand (l'unité en petit), « soulevées » en étiquette dessous. Avec
    /// `unitInline`, le mot suit le nombre sur la ligne (« 142 séances »). Avec `order`, il entre à ce rang et le nombre monte
    /// de zéro.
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

    /// Un chiffre déjà écrit avec son unité (« 12 semaines », « 412,3 t ») : le nombre en grand et fin, l'unité en petit. `size`
    /// est la taille par défaut : elle suit Dynamic Type (`figureSize`).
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

/// La grille de l'année et ses repères de mois sous les colonnes : sur une année longue, le début de chaque trimestre
/// (« janv. », « avr. », « juil. », « oct. ») sous la semaine où il tombe ; sur une année courte, le premier mois couvert et
/// décembre aux deux bouts.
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

    /// Chaque repère part de la colonne de sa semaine, au même pas que la grille (la largeur partagée entre les colonnes, au
    /// plus `maxPitch`). Le texte caché donne la hauteur de la ligne, à toute taille de texte.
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

    /// Le 31 décembre : la grille va jusqu'à la semaine qui le contient.
    private var lastDay: Date {
        let components = DateComponents(year: review.year, month: 12, day: 31)
        return calendar.date(from: components) ?? review.end
    }
}

/// La marque : PULSE en capitales mono espacées, précédée d'un point d'encre, comme sur les cartes de partage.
struct YearWordmark: View {
    /// Le point grandit avec le mot, en `.caption` comme lui.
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
