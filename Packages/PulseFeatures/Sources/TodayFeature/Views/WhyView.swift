import PulseDesignSystem
import PulseDomain
import SwiftUI

/// « Pourquoi ce score ? » : la lecture de la nuit, ce que le moteur a changé, les signaux du score et la formule,
/// puis les choix secondaires. Poussé dans la pile de l'accueil depuis la carte de récupération ou le bouton « Pourquoi ? ».
/// « Valider et démarrer » (ou la mobilité, ou la reprise) est ancré en bas, comme sur l'accueil : il reste sous le pouce
/// sans faire défiler tout l'écran.
struct WhyView: View {
    let model: TodayModel
    /// Lance la séance affichée.
    let onStart: () -> Void
    /// Rouvre la séance en cours.
    let onResume: () -> Void

    var body: some View {
        ScrollView {
            if let why = model.why {
                VStack(alignment: .leading, spacing: 20) {
                    ReadingCard(text: why.reading, spokenText: why.spokenReading)
                    ChangesSection(changes: why.changes)
                    SignalsSection(signals: why.signals, formula: why.formula, feeling: why.feeling, rule: why.rule)
                    if !model.lastEveningImpacts.isEmpty {
                        WhyEveningSection(impacts: model.lastEveningImpacts)
                    }
                    if !why.details.isEmpty {
                        WhyDetailsSection(details: why.details)
                    }
                    if model.canGiveFeeling {
                        WhyFeelingSection(model: model)
                    }
                    SecondaryActions(model: model, why: why)
                }
                .padding(PulseMetrics.spacing)
            }
        }
        .pulseScreenBackground(aura: 0.6)
        .pulseDockedAction(isPresented: model.why?.primaryAction != nil) {
            if let action = model.why?.primaryAction {
                Button(action.title) { start(action) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        // Le même mot que le lien de la carte : l'écran explique le score, qu'il ait adapté la séance ou non.
        .navigationTitle(String(localized: "Pourquoi ce score ?", bundle: .module))
        .pulseInlineTitle()
    }

    private func start(_ action: WhyContent.Action) {
        switch action {
        case .startSession: onStart()
        case .startMobility: model.startMobility()
        case .resumeSession: onResume()
        }
    }
}

/// « Lecture de ce matin » sur la carte opale. La trame s'efface derrière l'en-tête et le paragraphe : la lumière du coin haut
/// droit tombait en plein sur la première ligne et la rendait illisible.
private struct ReadingCard: View {
    let text: String
    let spokenText: String

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 6) {
                // L'en-tête de toutes les dalles opales : l'étiquette d'instrument de la carte de récupération.
                Text(String(localized: "Lecture de ce matin", bundle: .module))
                    .pulseEyebrow(PulsePalette.opalMuted)
                    .accessibilityAddTraits(.isHeader)
                    .opalClearing()
                Text(text)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(PulsePalette.opalInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(spokenText)
                    .opalClearing()
            }
        }
    }
}

// MARK: - Ce que le moteur a changé

private struct ChangesSection: View {
    let changes: [WhyContent.Change]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Ce que le moteur a changé", bundle: .module))
            ObsidianCard {
                VStack(spacing: 0) {
                    ForEach(changes.indices, id: \.self) { index in
                        if index > 0 {
                            Divider().overlay(PulsePalette.line)
                        }
                        ChangeRow(change: changes[index])
                    }
                }
            }
        }
    }
}

/// La pastille (« −4 », « 7,5 », « = »), le titre et ce que l'ajustement change ; empilés aux tailles d'accessibilité.
/// La pastille n'est pas lue : le titre dit déjà la même chose.
private struct ChangeRow: View {
    let change: WhyContent.Change
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PulseSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PulseSpacing.md))
        layout {
            pill
            VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                Text(change.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                if let detail = change.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, PulseSpacing.md)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(change.accessibilityLabel)
    }

    private var pill: some View {
        let palette = PulsePalette.accent(for: theme)
        return Text(change.pill)
            .font(.system(.footnote, weight: .bold).monospacedDigit())
            .foregroundStyle(Color(palette.accent))
            .lineLimit(1)
            .padding(.horizontal, PulseSpacing.sm)
            .frame(minWidth: 44, minHeight: 32)
            .background(palette.soft, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Les signaux

private struct SignalsSection: View {
    let signals: [WhyContent.Signal]
    let formula: String
    let feeling: String?
    let rule: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(sectionTitle)
            ObsidianCard {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(signals.indices, id: \.self) { index in
                        SignalBar(signal: signals[index])
                    }
                    if !signals.isEmpty {
                        Divider().overlay(PulsePalette.line)
                    }
                    VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                        Text(formula)
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(PulsePalette.text)
                        if let feeling {
                            Text(feeling)
                                .font(.footnote.weight(.semibold).monospacedDigit())
                                .foregroundStyle(PulsePalette.text)
                        }
                        Text(rule)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var sectionTitle: String {
        switch signals.count {
        case 1: String(localized: "Le signal", bundle: .module)
        case 2: String(localized: "Les deux signaux", bundle: .module)
        default: String(localized: "Les trois signaux", bundle: .module)
        }
    }
}

/// Le titre et la valeur sur une ligne, la barre dessous, colorée par la catégorie que cette valeur atteindrait. La valeur est écrite :
/// la couleur ne porte jamais seule l'information.
private struct SignalBar: View {
    let signal: WhyContent.Signal
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: PulseSpacing.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PulseSpacing.sm))
            layout {
                Text(signal.title)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(signal.score)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(PulsePalette.text)
            }
            track
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(signal.accessibilityLabel)
    }

    private var track: some View {
        let tone = RecoveryCategory(score: Double(signal.score)).tone.color(onOpal: false)
        let fraction = min(1, max(0, Double(signal.score) / 100))
        return Capsule()
            .fill(PulsePalette.surface2)
            .frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tone)
                        .frame(width: proxy.size.width * fraction)
                }
            }
    }
}

// MARK: - Boutons

/// « Rétablir la séance d'origine » ou « Revenir à l'ajustée », et le dernier mot. L'action principale est ancrée en bas
/// (`WhyView`).
private struct SecondaryActions: View {
    let model: TodayModel
    let why: WhyContent

    var body: some View {
        VStack(spacing: PulseSpacing.sm) {
            if let restoreTitle = why.restoreTitle {
                Button(restoreTitle) {
                    Task { await model.toggleOriginalSessionFromWhy() }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            Text(String(localized: "Tu gardes toujours le dernier mot.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, PulseSpacing.xs)
        }
    }
}

#if DEBUG
import CheckInFeature
import PulseServices

/// Prépare le modèle de l'aperçu, le rafraîchit (et enregistre `answers` quand les nuits ne suffisent pas), puis montre l'écran
/// dans une pile de navigation.
private struct WhyPreviewHost: View {
    let scenario: HealthScenario
    var answers: [CheckInQuestion: Int] = [:]
    @State private var model: TodayModel?

    var body: some View {
        NavigationStack {
            if let model {
                WhyView(model: model, onStart: {}, onResume: {})
            } else {
                ProgressView()
            }
        }
        .task {
            let prepared = await TodayPreviewSupport.model(scenario: scenario, now: TodayPreviewSupport.date(day: 2, hour: 8))
            await prepared.refresh()
            if !answers.isEmpty {
                prepared.checkIn.selection = answers
                await prepared.submitCheckIn()
            }
            model = prepared
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Score mesuré, fatigue") {
    WhyPreviewHost(scenario: .badNight)
}

#Preview("Score estimé") {
    WhyPreviewHost(scenario: .threeNights, answers: [.sleep: 3, .pain: 3, .motivation: 3])
}

#Preview("Surmenage") {
    WhyPreviewHost(scenario: .threeNights, answers: [.sleep: 0, .pain: 1, .motivation: 0])
}

#Preview("Score mesuré, accessibilité 3") {
    WhyPreviewHost(scenario: .badNight)
        .dynamicTypeSize(.accessibility3)
}
#endif
