import CheckInFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Screen 7, `calibration`: the reading of the nights, then the first score with its baseline, or the check-in in its place.
struct CalibrationView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        switch model.calibration {
        case .idle:
            ReadingView(progress: 0)
        case .reading(let progress):
            ReadingView(progress: progress)
        case .scored(let recovery, let baseline):
            ScoredView(model: model, recovery: recovery, baseline: baseline)
        case .needsCheckIn:
            checkIn
        }
    }

    /// No measured score: three questions instead. Same skeleton as the other screens: the content scrolls, the button stays
    /// at the bottom, inactive while a question awaits its answer; the save error shows just above it.
    private var checkIn: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(title: String(localized: "Trois questions pour ton premier score", bundle: .module),
                            subtitle: explanation)
            CheckInQuestions(form: model.checkIn)
            Text(CheckInText.increaseNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
        } footer: {
            OnboardingButton(
                title: String(localized: "Utiliser ce score aujourd'hui", bundle: .module),
                identifier: OnboardingIdentifiers.checkInSubmit, style: PrimaryButtonStyle()
            ) { await model.submitCheckIn() }
                .disabled(model.checkIn.answers == nil)
        }
    }

    private var explanation: String {
        OnboardingCopy.calibrationExplanation(healthSkipped: model.healthSkipped)
    }
}

/// Reading the last 60 days of Apple Health: each signal is ticked off as it is read, then the score. Ticks are paced so each
/// one shows, but never run ahead of the real progress.
private struct ReadingView: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownDone = 0

    /// The pause between two ticks when several arrive at once.
    private static let tickInterval: Duration = .milliseconds(220)

    var body: some View {
        let target = ReadingChecklist.doneCount(progress: min(max(progress, 0), 1))
        // Centered when it fits; scrolling otherwise (a small iPhone at accessibility sizes), where the title used to slide
        // over the step bar and the last lines fell off the screen.
        ViewThatFits(in: .vertical) {
            content(spaced: true)
            ScrollView { content(spaced: false) }
                .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(localized: "Lecture de tes nuits…", bundle: .module)))
        .accessibilityValue(Text(progress.formatted(.percent.precision(.fractionLength(0)))))
        .sensoryFeedback(.impact(weight: .light), trigger: shownDone)
        .task(id: target) { await catchUp(to: target) }
    }

    /// The title and the checklist; `spaced` centers them with spacers, left out in the scroll view.
    private func content(spaced: Bool) -> some View {
        let items = ReadingChecklist.items
        return VStack(alignment: .leading, spacing: PulseSpacing.xl) {
            if spaced { Spacer() }
            OnboardingTitle(
                title: String(localized: "Lecture de tes nuits…", bundle: .module),
                subtitle: String(localized: "Pulse calcule ta récupération de ce matin.", bundle: .module))
                .pulseEntrance(order: 0)
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    ReadingChecklistRow(title: item.title, state: state(of: index))
                        .pulseEntrance(order: index + 1)
                }
            }
            if spaced {
                Spacer()
                Spacer()
            }
        }
        .padding(PulseMetrics.spacing)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func state(of index: Int) -> ReadingChecklistRow.State {
        if index < shownDone { return .done }
        return index == shownDone ? .current : .pending
    }

    /// Ticks one line at a time up to `target`; at once with reduced motion. A newer target cancels this run and carries on.
    private func catchUp(to target: Int) async {
        guard !reduceMotion else {
            shownDone = max(shownDone, target)
            return
        }
        while shownDone < target {
            try? await Task.sleep(for: Self.tickInterval)
            if Task.isCancelled { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { shownDone += 1 }
        }
    }
}

/// One line of the reading checklist: an empty ring, a pulsing dotted ring while it is being read, a filled tick once read.
private struct ReadingChecklistRow: View {
    enum State {
        case pending
        case current
        case done
    }

    let title: String
    let state: State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: PulseSpacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(state == .pending ? PulsePalette.muted : PulsePalette.text)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: state == .current && !reduceMotion)
                .frame(width: 28)
            Text(title)
                .font(.body)
                .foregroundStyle(state == .pending ? PulsePalette.muted : PulsePalette.text)
            Spacer(minLength: 0)
        }
    }

    private var symbol: String {
        switch state {
        case .pending: "circle"
        case .current: "circle.dotted"
        case .done: "checkmark.circle.fill"
        }
    }
}

#if DEBUG
#Preview("Good night") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
}

#Preview("Three nights") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
}

#Preview("Good night, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
        .dynamicTypeSize(.accessibility3)
}

#Preview("Three nights, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
        .dynamicTypeSize(.accessibility3)
}
#endif
