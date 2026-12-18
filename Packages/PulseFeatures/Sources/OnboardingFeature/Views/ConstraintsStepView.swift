import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Écran 5, `contraintes` : jours de repos obligatoires, matériel accessible et douleurs. Rien n'est obligatoire.
struct ConstraintsStepView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(
                title: String(localized: "Tes contraintes", bundle: .module),
                subtitle: String(localized: "Pulse construit ta semaine et tes séances autour d'elles.", bundle: .module))
            restDaysSection
            equipmentSection
            painSection
        } footer: {
            OnboardingButton(
                title: String(localized: "Continuer", bundle: .module), identifier: OnboardingIdentifiers.constraintsContinue,
                style: PrimaryButtonStyle()
            ) { await model.continueFromConstraints() }
        }
    }

    /// Les jours de repos, et un avertissement quand ils ne laissent pas assez de jours pour les séances demandées.
    private var restDaysSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            OnboardingSectionTitle(String(localized: "Jours de repos obligatoires", bundle: .module))
            WeekdayToggleRow(selection: restDaysBinding)
            if model.sessionsExceedFreeDays {
                Label {
                    Text(String(
                        localized: "Plus de séances que de jours libres : retire une séance ou un jour de repos.", bundle: .module))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .accessibilityHidden(true)
                }
                .font(.footnote)
                .foregroundStyle(PulsePalette.warn)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        // L'avertissement apparaît sous le doigt qui vient de cocher un jour : on le dit.
        .pulseAnnounce(model.sessionsExceedFreeDays ? Self.tooManySessionsAnnouncement : nil)
    }

    private static var tooManySessionsAnnouncement: String {
        String(localized: "Plus de séances que de jours libres", bundle: .module)
    }

    private var equipmentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            OnboardingSectionTitle(String(localized: "Matériel accessible", bundle: .module))
            equipmentCard(
                .fullGym, systemImage: "building.2.fill", title: String(localized: "Salle complète", bundle: .module),
                detail: String(localized: "Barres, machines, poulies", bundle: .module))
            equipmentCard(
                .homeGym, systemImage: "house.fill", title: String(localized: "Home gym", bundle: .module),
                detail: String(localized: "Haltères, banc, élastiques", bundle: .module))
            equipmentCard(
                .bodyweight, systemImage: "figure.core.training", title: String(localized: "Poids du corps", bundle: .module),
                detail: String(localized: "Aucun matériel", bundle: .module))
        }
    }

    private func equipmentCard(_ access: EquipmentAccess, systemImage: String, title: String, detail: String) -> some View {
        OnboardingOptionCard(
            systemImage: systemImage, title: title, detail: detail, isSelected: model.profile.equipmentAccess == access
        ) { model.profile.equipmentAccess = access }
    }

    private var painSection: some View {
        let title = String(localized: "Douleurs ou limitations actuelles", bundle: .module)
        return VStack(alignment: .leading, spacing: 10) {
            OnboardingSectionTitle(title)
            MultiChoicePills(
                options: PainArea.allCases.map { (value: PainChoice.area($0), label: $0.onboardingName) }
                    + [(value: PainChoice.none, label: String(localized: "Aucune", bundle: .module))],
                selection: painBinding, groupLabel: title)
            Text(String(
                localized: "Les mouvements à risque pour les zones cochées sont remplacés par leur alternative.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
        }
    }

    // MARK: - Liens

    /// La rangée travaille sur un ensemble ; le profil garde les jours dans l'ordre de la semaine.
    private var restDaysBinding: Binding<Set<Weekday>> {
        Binding(
            get: { Set(model.profile.restWeekdays) },
            set: { newValue in model.profile.restWeekdays = Weekday.allCases.filter(newValue.contains) }
        )
    }

    private var painBinding: Binding<Set<PainChoice>> {
        Binding(
            get: { PainChoice.selection(for: model.profile.painAreas) },
            set: { newValue in
                model.profile.painAreas = PainChoice.areas(from: newValue, previous: model.profile.painAreas)
            }
        )
    }
}

#if DEBUG
#Preview {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .constraints))
}

#Preview("Contraintes, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .constraints))
        .dynamicTypeSize(.accessibility3)
}
#endif
