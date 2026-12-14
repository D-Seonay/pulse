import PulseContent
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Écran « Ton programme » : le modèle recommandé en grand, avec sa semaine ; les autres en lignes, rangés selon qu'ils
/// tiennent ou non dans les séances par semaine demandées ; puis « Je construis le mien ». Chaque modèle annonce la semaine
/// que son adoption donnera, pas celle de sa fiche.
struct ProgramStepView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        let choices = model.programChoices
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(
                title: String(localized: "Ton programme", bundle: .module),
                subtitle: String(
                    localized: "Pulse l'adapte à ton matériel, à tes douleurs et à tes jours de repos.", bundle: .module))
            WeekPreviewLegend()
            if let recommended = choices.recommended {
                RecommendedProgramCard(choice: recommended, isSelected: isSelected(recommended)) { select(recommended) }
            }
            group(OnboardingCopy.fittingProgramsTitle(sessions: model.profile.trainingDaysPerWeek), choices.fitting)
            group(OnboardingCopy.largerProgramsTitle, choices.larger)
            customCard
        } footer: {
            OnboardingButton(
                title: buttonTitle(choices), identifier: OnboardingIdentifiers.programAdopt, style: PrimaryButtonStyle()
            ) { await model.adoptProgram() }
        }
    }

    /// Un groupe de modèles en lignes, sous son titre ; rien quand il est vide.
    @ViewBuilder
    private func group(_ title: String, _ list: [ProgramChoice]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .pulseEyebrow()
                    .padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
                PulseListCard {
                    ForEach(list) { choice in
                        ProgramChoiceRow(choice: choice, isSelected: isSelected(choice)) { select(choice) }
                    }
                }
            }
        }
    }

    private var customCard: some View {
        OnboardingOptionCard(
            systemImage: "square.and.pencil", title: String(localized: "Je construis le mien", bundle: .module),
            detail: String(
                localized: "Pas de programme pour l'instant : tu crées tes propres routines dans l'onglet Séance.",
                bundle: .module),
            isSelected: model.choseCustomProgram
        ) { model.choseCustomProgram = true }
    }

    private func isSelected(_ choice: ProgramChoice) -> Bool {
        !model.choseCustomProgram && model.selectedTemplateID == choice.id
    }

    private func select(_ choice: ProgramChoice) {
        guard !isSelected(choice) else { return }
        model.selectedTemplateID = choice.id
        model.choseCustomProgram = false
        PulseHaptics.selection()
    }

    /// « Adopter Full Body », ou « Continuer sans programme » pour « Je construis le mien ».
    private func buttonTitle(_ choices: ProgramChoices) -> String {
        let all = [choices.recommended].compactMap { $0 } + choices.fitting + choices.larger
        guard !model.choseCustomProgram, let selected = all.first(where: { $0.id == model.selectedTemplateID }) else {
            return String(localized: "Continuer sans programme", bundle: .module)
        }
        return OnboardingCopy.adoptTitle(programName: selected.template.name.localized)
    }
}

/// La carte du modèle recommandé : nom, badge, la semaine que l'adoption donnera (en mots puis jour par jour) et, quand le
/// modèle est raccourci aux séances demandées, ce qui reste de côté. La phrase de sa fiche n'est montrée que pour un modèle
/// entier : raccourci, elle annoncerait des séances que la semaine n'a pas.
struct RecommendedProgramCard: View {
    let choice: ProgramChoice
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous)
        Button(action: onSelect) {
            ObsidianCard {
                VStack(alignment: .leading, spacing: 10) {
                    header(palette)
                    Text(OnboardingCopy.weekSummary(strength: choice.plan.strength, runs: choice.plan.runs))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .multilineTextAlignment(.leading)
                    if choice.plan.unplacedRoutines == 0 {
                        Text(choice.template.summary.localized)
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .multilineTextAlignment(.leading)
                    }
                    WeekPreviewRow(days: choice.plan.week)
                    if let note = OnboardingCopy.unplacedRoutines(choice.plan.unplacedRoutines) {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .overlay(shape.strokeBorder(isSelected ? Color(palette.accent) : .clear, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Le nom et le badge « Recommandé » sur une ligne ; le badge passe sous le nom aux tailles d'accessibilité.
    @ViewBuilder
    private func header(_ palette: AccentPalette) -> some View {
        let name = Text(choice.template.name.localized)
            .font(.headline)
            .foregroundStyle(PulsePalette.text)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                name
                recommendedBadge(palette)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                name
                Spacer(minLength: 0)
                recommendedBadge(palette)
            }
        }
    }

    private func recommendedBadge(_ palette: AccentPalette) -> some View {
        Text(String(localized: "Recommandé", bundle: .module))
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(Color(palette.accent))
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background(palette.soft, in: Capsule())
    }
}

/// La ligne d'un autre modèle : son nom, sa semaine en mots, la même semaine en sept petites cases et la coche du choix. Aux
/// tailles d'accessibilité les cases passent sous le texte.
struct ProgramChoiceRow: View {
    let choice: ProgramChoice
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Button(action: onSelect) {
            HStack(spacing: 12) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        texts
                        MiniWeekRow(days: choice.plan.week)
                    }
                    Spacer(minLength: 0)
                } else {
                    texts
                    Spacer(minLength: 8)
                    MiniWeekRow(days: choice.plan.week)
                }
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color(palette.accent) : PulsePalette.muted)
            }
            .pulseListRow(tinted: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProgramWeekPreview.choiceLabel(for: choice))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(choice.template.name.localized)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(PulsePalette.text)
            Text(OnboardingCopy.weekSummary(strength: choice.plan.strength, runs: choice.plan.runs))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .multilineTextAlignment(.leading)
    }
}

/// La semaine d'une ligne, en sept petites cases : les mêmes pictogrammes que la légende, un repos en pointillés.
struct MiniWeekRow: View {
    let days: [WeekPreviewDay]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(days.indices, id: \.self) { index in
                cell(days[index].kind)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ kind: WeekPreviewDay.Kind) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        if let systemImage = kind.systemImage {
            Image(systemName: systemImage)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(kind == .run ? PulsePalette.run : PulsePalette.text)
                .frame(width: 15, height: 15)
                .background(kind == .run ? PulsePalette.runSoft : PulsePalette.surface2, in: shape)
        } else {
            shape
                .strokeBorder(PulsePalette.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                .frame(width: 15, height: 15)
        }
    }
}

/// Les sept jours L à D : la couleur ne porte pas seule le type de jour. Un pictogramme (haltère, coureur) marque une séance, et
/// un repos est tracé en pointillés.
struct WeekPreviewRow: View {
    let days: [WeekPreviewDay]
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days.indices, id: \.self) { index in
                cell(days[index])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProgramWeekPreview.accessibilityLabel(for: days))
    }

    private func cell(_ day: WeekPreviewDay) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return VStack(spacing: 2) {
            Text(day.weekday.onboardingInitial)
                .font(.system(.footnote, weight: .bold))
            if let systemImage = day.kind.systemImage {
                Image(systemName: systemImage)
                    .font(.caption2)
            }
        }
        .foregroundStyle(foreground(day.kind))
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(background(day.kind), in: shape)
        .overlay {
            if day.kind == .rest {
                shape.strokeBorder(PulsePalette.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
    }

    private func foreground(_ kind: WeekPreviewDay.Kind) -> Color {
        switch kind {
        case .strength: Color(PulsePalette.accent(for: theme).accent)
        case .run: PulsePalette.run
        case .rest: PulsePalette.muted
        }
    }

    private func background(_ kind: WeekPreviewDay.Kind) -> Color {
        switch kind {
        case .strength: PulsePalette.accent(for: theme).soft
        case .run: PulsePalette.runSoft
        case .rest: PulsePalette.surface2
        }
    }
}

/// La légende des aperçus de semaine : un pictogramme par type de jour, avec son nom. Les cartes la lisent déjà jour par jour à
/// VoiceOver, la légende est donc masquée.
struct WeekPreviewLegend: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { items }
            VStack(alignment: .leading, spacing: 6) { items }
        }
        .font(.footnote)
        .foregroundStyle(PulsePalette.text2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var items: some View {
        item(WeekPreviewDay.Kind.strength.localizedName.capitalized) {
            if let image = WeekPreviewDay.Kind.strength.systemImage { Image(systemName: image) }
        }
        item(WeekPreviewDay.Kind.run.localizedName.capitalized) {
            if let image = WeekPreviewDay.Kind.run.systemImage { Image(systemName: image) }
        }
        item(WeekPreviewDay.Kind.rest.localizedName.capitalized) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(PulsePalette.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(width: 14, height: 14)
        }
    }

    private func item(_ title: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(title)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .program))
}

#Preview("Programme, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .program))
        .dynamicTypeSize(.accessibility3)
}
#endif
