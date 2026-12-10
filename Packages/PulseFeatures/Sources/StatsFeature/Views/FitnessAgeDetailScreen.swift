import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// Le détail de l'âge de forme, poussé depuis sa carte : la VO2 max retenue et sa date, la moyenne des gens de son âge, le
/// calcul et sa source en clair, ce qui fait bouger le chiffre, et la mention « Repère d'entraînement, pas un avis médical. ».
/// Pas de graphique dans cette version.
struct FitnessAgeDetailScreen: View {
    let model: StatsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if case .estimate(let estimate) = model.fitnessAge {
                    content(estimate)
                } else {
                    // La mesure a disparu pendant que l'écran était ouvert (relecture) : la carte dit quoi faire.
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

    /// « 44,8 mL/kg/min » et sa précision ; VoiceOver dit l'unité en toutes lettres.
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

#Preview("Âge de forme, détail") {
    FitnessAgeDetailPreview()
}

#Preview("Âge de forme, détail, accessibilité 5") {
    FitnessAgeDetailPreview()
        .dynamicTypeSize(.accessibility5)
}
#endif
