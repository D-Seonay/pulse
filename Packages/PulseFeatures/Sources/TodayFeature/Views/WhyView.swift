import PulseDesignSystem
import PulseDomain
import SwiftUI

/// « Pourquoi ce score ? »: the night's reading, what the engine changed, the score signals and the formula,
/// then the secondary choices. Pushed onto the Today tab stack from the recovery card or the « Pourquoi ? » button.
/// « Valider et démarrer » (or mobility, or the resume) is docked at the bottom, as on the Today tab: it stays under the thumb
/// without scrolling the whole screen.
struct WhyView: View {
    let model: TodayModel
    /// Starts the displayed session.
    let onStart: () -> Void
    /// Reopens the session in progress.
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
        // The same word as the card link: the screen explains the score, whether or not it adapted the session.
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

/// « Lecture de ce matin » on the opal card. The halftone fades behind the header and the paragraph: the light from the top
/// right corner fell right on the first line and made it unreadable.
private struct ReadingCard: View {
    let text: String
    let spokenText: String

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 6) {
                // The header of all opal slabs: the instrument label of the recovery card.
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

// MARK: - What the engine changed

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

/// The pill (« −4 », « 7,5 », « = »), the title and what the adjustment changes; stacked at accessibility sizes.
/// The pill is not read: the title already says the same thing.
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

// MARK: - Signals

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

/// The title and value on one line, the bar below, colored by the category this value would reach. The value is written:
/// color never carries the information alone.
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

// MARK: - Buttons

/// « Rétablir la séance d'origine » or « Revenir à l'ajustée », and the last word. The main action is docked at the bottom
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

/// Prepares the preview model, refreshes it (and saves `answers` when the nights are not enough), then shows the screen
/// in a navigation stack.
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

#Preview("Measured score, fatigue") {
    WhyPreviewHost(scenario: .badNight)
}

#Preview("Estimated score") {
    WhyPreviewHost(scenario: .threeNights, answers: [.sleep: 3, .pain: 3, .motivation: 3])
}

#Preview("Overreaching") {
    WhyPreviewHost(scenario: .threeNights, answers: [.sleep: 0, .pain: 1, .motivation: 0])
}

#Preview("Measured score, accessibility 3") {
    WhyPreviewHost(scenario: .badNight)
        .dynamicTypeSize(.accessibility3)
}
#endif
