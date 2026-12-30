import Charts
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// The fitness age detail, pushed from its card: the VO2 max used and its date, the average of people of the same age,
/// the calculation and its source in plain words, what moves the number, and the line « Repère d'entraînement, pas un avis médical. ».
/// The VO2 max card carries the curve of the 90 days' measures once there are at least two.
struct FitnessAgeDetailScreen: View {
    let model: StatsModel
    @State private var samples: [TimedSample] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if case .estimate(let estimate) = model.fitnessAge {
                    content(estimate)
                } else {
                    // The measurement disappeared while the screen was open (re-read): the card says what to do.
                    FitnessAgeCard(reading: model.fitnessAge, failed: model.fitnessAgeFailed, isAuthorizing: model.isAuthorizingFitnessAge,
                                   calendar: model.environment.calendar, today: model.environment.now(),
                                   onAuthorize: { Task { await model.authorizeFitnessAge() } }, onOpen: {},
                                   onRetry: { Task { await model.retryFitnessAge() } })
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(FitnessAgeText.title)
        .pulseInlineTitle()
        .accessibilityIdentifier(StatsIdentifiers.fitnessAgeDetail)
        .task { samples = (try? await model.environment.fitnessAge.recentSamples()) ?? [] }
    }

    @ViewBuilder
    private func content(_ estimate: FitnessAgeEstimate) -> some View {
        let calendar = model.environment.calendar
        let today = model.environment.now()
        ObsidianCard {
            FitnessAgeSummary(estimate: estimate, calendar: calendar, today: today)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(FitnessAgeText.spoken(estimate, calendar: calendar, today: today))
        }
        StatsChartCard(title: FitnessAgeText.vo2MaxTitle) {
            measure(value: estimate.vo2Max,
                    caption: FitnessAgeText.measures(estimate, calendar: calendar, today: today))
            if samples.count >= 2 {
                VO2MaxCurve(samples: samples)
            }
            if let reference = estimate.referenceVO2Max, let caption = FitnessAgeText.referenceCaption(estimate) {
                Rectangle().fill(PulsePalette.line).frame(height: 1)
                Text(FitnessAgeText.referenceTitle)
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                measure(value: reference, caption: caption)
            }
        }
        paragraphs(title: FitnessAgeText.methodTitle, [FitnessAgeText.method(sex: estimate.sex), FitnessAgeText.source])
        paragraphs(title: FitnessAgeText.whatMovesItTitle, [FitnessAgeText.whatMovesIt])
        Text(FitnessAgeText.disclaimer)
            .font(.footnote)
            .foregroundStyle(PulsePalette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// « 44,8 mL/kg/min » and its precision; VoiceOver says the unit in full words.
    private func measure(value: Double, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(FitnessAgeText.vo2Max(value))
                .font(PulseFont.value(.title2))
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(caption)
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(FitnessAgeText.vo2MaxSpoken(value)), \(caption)")
    }

    private func paragraphs(title: String, _ texts: [String]) -> some View {
        StatsChartCard(title: title) {
            ForEach(texts, id: \.self) { text in
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The 90 days' VO2 max measures as a line with a dot per measure, the axis padded around the values.
private struct VO2MaxCurve: View {
    let samples: [TimedSample]

    var body: some View {
        let values = samples.map(\.value)
        let low = (values.min() ?? 0).rounded(.down) - 1
        let high = (values.max() ?? 0).rounded(.up) + 1
        let dateLabel = String(localized: "Date", bundle: .module)
        let valueLabel = FitnessAgeText.vo2MaxTitle
        Chart(samples, id: \.date) { sample in
            LineMark(x: .value(dateLabel, sample.date), y: .value(valueLabel, sample.value))
                .foregroundStyle(PulsePalette.ink)
                .interpolationMethod(.monotone)
            PointMark(x: .value(dateLabel, sample.date), y: .value(valueLabel, sample.value))
                .foregroundStyle(PulsePalette.ink)
                .symbolSize(18)
        }
        .chartYScale(domain: low...high)
        .chartXAxis {
            // Automatic dates: on the first day of each month only, measures within one month showed no date at all.
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(PulsePalette.line)
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(PulsePalette.text2)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(PulsePalette.line)
                AxisValueLabel().foregroundStyle(PulsePalette.text2)
            }
        }
        .frame(height: 120)
        .accessibilityLabel(FitnessAgeText.curveSpoken(samples))
    }
}

#if DEBUG
private struct FitnessAgeDetailPreview: View {
    @State private var model: StatsModel?

    var body: some View {
        NavigationStack {
            if let model {
                FitnessAgeDetailScreen(model: model)
            } else {
                ProgressView()
            }
        }
        .task {
            let loaded = await StatsPreviewSupport.model(view: .biometry)
            await loaded.load()
            model = loaded
        }
    }
}

#Preview("Fitness age, detail") {
    FitnessAgeDetailPreview()
}

#Preview("Fitness age, detail, accessibility 5") {
    FitnessAgeDetailPreview()
        .dynamicTypeSize(.accessibility5)
}
#endif
