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
                VStack(alignment: .leading, spacing: 4) {
                    figureText("\(records.beaten)", size: 112, numberColor: PulsePalette.signal)
                    Text(YearReviewText.recordsBeatenWord(records.beaten))
                        .pulseEyebrow(PulsePalette.text2)
                }
                if !records.gains.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        lead(String(localized: "Tes plus grands progrès", bundle: .module))
                        Text(YearReviewText.estimatedOneRepMax)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.muted)
                    }
                    VStack(spacing: 0) {
                        ForEach(records.gains) { gain in
                            gainRow(gain)
                        }
                    }
                }
            }
        }
    }

    func gainRow(_ gain: YearRecordGain) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(gain.name)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(YearReviewText.gainRange(gain))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            Spacer(minLength: 8)
            figureText(YearReviewText.gainDelta(gain), size: 30)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { rule }
    }

    var muscles: some View {
        let most = review.muscles.first?.sets ?? 1
        return VStack(alignment: .leading, spacing: 28) {
            lead(String(localized: "Les muscles que tu as le plus travaillés.", bundle: .module))
            VStack(alignment: .leading, spacing: 26) {
                ForEach(Array(review.muscles.enumerated()), id: \.element.id) { index, load in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(.footnote, design: .monospaced, weight: .medium))
                                .foregroundStyle(PulsePalette.muted)
                            Text(load.muscle.localizedName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(PulsePalette.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            figureText(YearReviewText.sets(load.sets), size: 30)
                        }
                        DotBar(fraction: most > 0 ? load.sets / most : 0,
                               color: index == 0 ? PulsePalette.signal : PulsePalette.ink)
                    }
                }
            }
            Text(YearReviewText.setsNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    func bodyPage(_ body: YearBody?) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            lead(String(localized: "Ce que ton corps a enregistré.", bundle: .module))
            ForEach(Array(YearReviewText.bodyLines(review, calendar: calendar).enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 6) {
                    Text(line.name)
                        .pulseEyebrow(PulsePalette.text2)
                    ValueUnitText.text(number: line.value, unit: line.unit, size: 56, unitFont: .title3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(line.detail)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            if body?.fitnessAge != nil {
                Text(String(localized: "Repère d'entraînement, pas un avis médical.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
            }
        }
    }

    var closing: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Voilà ton année.", bundle: .module))
                    .font(PulseFont.title(.largeTitle, weight: .semibold))
                    .foregroundStyle(PulsePalette.text)
                Text(String(localized: "À partager si tu veux, à garder pour toi sinon.", bundle: .module))
                    .font(.body)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text(YearReviewText.title(year: review.year))
                        .pulseEyebrow(PulsePalette.text2)
                    Spacer()
                    YearWordmark()
                }
                YearDotGrid(weeks: YearReviewText.gridLevels(review),
                            highlighted: YearReviewText.streakColumns(review.regularity))
                    .frame(maxWidth: .infinity, alignment: .leading)
                let metrics = YearReviewText.closingMetrics(review)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 20) {
                    ForEach(Array(stride(from: 0, to: metrics.count, by: 2)), id: \.self) { start in
                        GridRow {
                            ForEach(metrics[start..<min(start + 2, metrics.count)], id: \.label) { line in
                                figure(line, size: 40)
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
}
