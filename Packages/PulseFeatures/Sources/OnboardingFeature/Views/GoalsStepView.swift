import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Écran 4, `objectifs` : le curseur force / endurance, les séances par semaine, la semaine que Pulse proposera et, quand
/// elle compte des sorties, le niveau en course. Repos, matériel et douleurs sont sur l'écran suivant.
struct GoalsStepView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(
                title: String(localized: "Ton équilibre", bundle: .module),
                subtitle: String(
                    localized: "Pulse répartit tes semaines entre force et endurance selon cet équilibre.", bundle: .module))
            ObsidianCard {
                FocusSlider(focus: $model.profile.focus)
            }
            sessionsSection
            proposalCard
            if model.asksRunningLevel { runningLevelSection }
        } footer: {
            OnboardingButton(
                title: String(localized: "Continuer", bundle: .module), identifier: OnboardingIdentifiers.goalsContinue,
                style: PrimaryButtonStyle()
            ) { await model.continueFromGoals() }
        }
    }

    private var sessionsSection: some View {
        let title = String(localized: "Séances par semaine", bundle: .module)
        return VStack(alignment: .leading, spacing: 10) {
            OnboardingSectionTitle(title)
            ChoicePills(
                options: (2...6).map { (value: $0, label: String($0)) },
                selection: model.optionalBinding(\.trainingDaysPerWeek), groupLabel: title,
                spokenLabel: { OnboardingCopy.sessionsPerWeekLabel($0) })
        }
    }

    /// La semaine que le curseur et les séances donnent, dite en mots : elle change sous le doigt.
    private var proposalCard: some View {
        let proposal = model.weekProposal
        return VStack(alignment: .leading, spacing: 2) {
            Text(OnboardingCopy.weekSummary(strength: proposal.strength, runs: proposal.runs))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(PulsePalette.text)
            Text(String(localized: "C'est la semaine que Pulse te proposera.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PulseMetrics.spacing)
        .padding(.vertical, 14)
        .background(PulsePalette.surface2, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var runningLevelSection: some View {
        let title = String(localized: "Ton niveau en course", bundle: .module)
        return VStack(alignment: .leading, spacing: 10) {
            OnboardingSectionTitle(title)
            ChoicePills(
                options: Array(zip(TrainingLevel.allCases, [
                    String(localized: "Je débute", bundle: .module),
                    String(localized: "Je cours régulièrement", bundle: .module),
                    String(localized: "Je prépare des courses", bundle: .module)
                ])).map { (value: $0.0, label: $0.1) },
                selection: model.optionalBinding(\.runningLevel), groupLabel: title)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .goals))
}

#Preview("Objectifs, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .goals))
        .dynamicTypeSize(.accessibility3)
}
#endif
