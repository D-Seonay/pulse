import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Les pages Records, Muscles, Corps et la page de fin du bilan de l'année.
extension YearReviewPageView {
    @ViewBuilder
    var records: some View {
        if let records = review.records {
            VStack(alignment: .leading, spacing: 28) {
                // Le nombre de records monte, gonfle un instant à mi-course et se pose.
                YearReveal(order: 1, duration: YearRevealTiming.countDuration) { progress in
                    VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                        figureText(YearCountUp.partial("\(records.beaten)", progress: progress), size: 112,
                                   numberColor: PulsePalette.gold)
                            .scaleEffect(1 + 0.12 * sin(.pi * progress), anchor: .bottomLeading)
                        Text(YearReviewText.recordsBeatenWord(records.beaten))
                            .pulseEyebrow(PulsePalette.text2)
                    }
                }
                if !records.gains.isEmpty {
                    VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                        lead(String(localized: "Tes plus grands progrès", bundle: .module))
                        Text(YearReviewText.estimatedOneRepMax)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.muted)
                    }
                    .yearReveal(3)
                    VStack(spacing: 0) {
                        ForEach(Array(records.gains.enumerated()), id: \.element.id) { index, gain in
                            YearReveal(order: 4 + index, duration: YearRevealTiming.countDuration) { progress in
                                gainRow(gain, progress: progress)
                            }
                        }
                    }
                }
            }
        }
    }

    func gainRow(_ gain: YearRecordGain, progress: Double = 1) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(gain.name)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(YearReviewText.gainRange(gain))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            Spacer(minLength: PulseSpacing.sm)
            figureText(YearCountUp.partial(YearReviewText.gainDelta(gain), progress: progress), size: 30)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { rule }
    }

    var muscles: some View {
        let most = review.muscles.first?.sets ?? 1
        return VStack(alignment: .leading, spacing: 28) {
            lead(String(localized: "Les muscles que tu as le plus travaillés.", bundle: .module))
                .yearReveal(1)
            VStack(alignment: .leading, spacing: 26) {
                ForEach(Array(review.muscles.enumerated()), id: \.element.id) { index, load in
                    // Chaque barre se remplit pendant que son nombre de séries monte.
                    YearReveal(order: 2 + index, duration: YearRevealTiming.countDuration) { progress in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
                                Text(String(format: "%02d", index + 1))
                                    .font(.system(.footnote, design: .monospaced, weight: .medium))
                                    .foregroundStyle(PulsePalette.muted)
                                Text(load.muscle.localizedName)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(PulsePalette.text)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: PulseSpacing.sm)
                                figureText(YearCountUp.partial(YearReviewText.sets(load.sets), progress: progress), size: 30)
                            }
                            DotBar(fraction: most > 0 ? progress * load.sets / most : 0,
                                   color: PulsePalette.ink)
                        }
                    }
                }
            }
            Text(YearReviewText.setsNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .yearReveal(2 + review.muscles.count)
        }
    }

    func bodyPage(_ body: YearBody?) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            lead(String(localized: "Ce que ton corps a enregistré.", bundle: .module))
                .yearReveal(1)
            ForEach(Array(YearReviewText.bodyLines(review, calendar: calendar).enumerated()), id: \.offset) { index, line in
                VStack(alignment: .leading, spacing: 6) {
                    Text(line.name)
                        .pulseEyebrow(PulsePalette.text2)
                    ValueUnitText.text(number: line.value, unit: line.unit, size: figureSize(56), unitFont: .title3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(line.detail)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
                .yearReveal(2 + index)
            }
            if body?.fitnessAge != nil {
                Text(String(localized: "Repère d'entraînement, pas un avis médical.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
                    .yearReveal(5)
            }
        }
    }

    var closing: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                Text(String(localized: "Voilà ton année.", bundle: .module))
                    .font(PulseFont.title(.largeTitle, weight: .semibold))
                    .foregroundStyle(PulsePalette.text)
                    .yearReveal(1)
                Text(String(localized: "À partager si tu veux, à garder pour toi sinon.", bundle: .module))
                    .font(.body)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .yearReveal(2)
            }
            // La carte se pose, sa grille se remplit, puis ses chiffres montent un par un.
            YearReveal(order: 3, duration: 1.8) { progress in
                closingCard(reveal: progress)
                    .scaleEffect(0.94 + 0.06 * progress)
            }
        }
    }

    private func closingCard(reveal: Double) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text(YearReviewText.title(year: review.year))
                    .pulseEyebrow(PulsePalette.text2)
                Spacer()
                YearWordmark()
            }
            YearDotGrid(weeks: YearReviewText.gridLevels(review),
                        highlighted: YearReviewText.streakColumns(review.regularity), reveal: reveal)
                .frame(maxWidth: .infinity, alignment: .leading)
            let metrics = YearReviewText.closingMetrics(review)
            Grid(alignment: .leading, horizontalSpacing: PulseSpacing.lg, verticalSpacing: 20) {
                ForEach(Array(stride(from: 0, to: metrics.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(Array(metrics[start..<min(start + 2, metrics.count)].enumerated()), id: \.element.label) { offset, line in
                            figure(line, size: 40, order: 6 + start + offset)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(PulsePalette.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous).strokeBorder(PulsePalette.line))
    }
}
