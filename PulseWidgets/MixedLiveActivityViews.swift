import AppIntents
import PulseDesignSystem
import PulseLiveActivity
import SwiftUI
import WidgetFeature

/// The displayed state of the mixed-day activity: the identifier comes from the attributes, the rest from `ContentState`. A stale
/// activity out of pause (no more updates, the app was killed) is « interrompue »: the timers freeze and the buttons disappear.
struct MixedActivityModel {
    let content: PulseMixedAttributes.ContentState
    var isStale = false

    var isPaused: Bool { content.isPaused }
    /// Every step is done: both times are stopped until the app saves the session, a few seconds later.
    var isFinished: Bool { content.isFinished && !isInterrupted }
    var isInterrupted: Bool { isStale && !isPaused }
    var isLastStep: Bool { content.stepNumber >= content.stepCount }
    /// The buttons act on the app: nothing to press once it is gone, nor once every step is done.
    var showsControls: Bool { !isInterrupted && !content.isFinished }
    var showsAdvance: Bool { !isPaused && !isInterrupted }

    /// The system timers start from these dates; `nil` when paused or interrupted: the frozen times are shown then.
    var stepTimerStart: Date? { isPaused || isInterrupted ? nil : content.stepTimerStart }
    var totalTimerStart: Date? { isPaused || isInterrupted ? nil : content.totalTimerStart }

    /// « Course · 1 km ».
    var stepLine: String { content.stepDetail.isEmpty ? content.stepTitle : "\(content.stepTitle) · \(content.stepDetail)" }
    var progressText: String { "\(content.stepNumber)/\(content.stepCount)" }

    var statusSymbol: String? {
        if isPaused { return "pause.fill" }
        if isFinished { return "checkmark" }
        return isInterrupted ? "exclamationmark.triangle.fill" : nil
    }

    /// « Terminé », from the widget's catalog.
    static var finishedTitle: String { String(localized: "Terminé") }

    var spokenLabel: String {
        var parts = [content.title, stepLine, progressText]
        if isPaused { parts.append(RunActivityText.pausedTitle) }
        if isFinished { parts.append(Self.finishedTitle) }
        if isInterrupted { parts.append(RunActivityText.interruptedTitle) }
        return parts.joined(separator: ", ")
    }
}

/// A time: system timer while running, frozen time when paused or interrupted.
struct MixedClockText: View {
    let start: Date?
    let frozenSeconds: Int

    var body: some View {
        Group {
            if let start {
                Text(timerInterval: start...Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            } else {
                Text(RunActivityText.elapsed(seconds: frozenSeconds))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// The current step: its title and its detail, read as a single unit by VoiceOver.
struct MixedStepHeadline: View {
    let state: MixedActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: state.content.stepTitle)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: "\(state.progressText) · \(state.content.stepDetail)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.spokenLabel)
    }
}

/// « Ensuite : <next> »; nothing on the last step.
struct MixedNextLine: View {
    let nextTitle: String?

    var body: some View {
        if let nextTitle {
            Text("Ensuite : \(nextTitle)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// The step timer (large), the total (small) and, when frozen, its state below.
struct MixedClockBlock: View {
    let state: MixedActivityModel
    let font: Font

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            MixedClockText(start: state.stepTimerStart, frozenSeconds: state.content.frozenStepSeconds)
                .font(font)
                .foregroundStyle(RunActivityStyle.accent)
                .accessibilityLabel(Text("Temps de l'étape"))
            HStack(spacing: 4) {
                Text("Total")
                MixedClockText(start: state.totalTimerStart, frozenSeconds: state.content.frozenTotalSeconds)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.75))
            .accessibilityElement(children: .combine)
            if state.isPaused {
                Text(RunActivityText.pausedTitle).font(.caption.weight(.semibold)).foregroundStyle(RunActivityStyle.accent)
            } else if state.isFinished {
                Text(MixedActivityModel.finishedTitle).font(.caption.weight(.semibold)).foregroundStyle(RunActivityStyle.accent)
            } else if state.isInterrupted {
                Text(RunActivityText.interruptedTitle).font(.caption.weight(.semibold)).foregroundStyle(RunActivityStyle.accent)
            }
        }
    }
}

/// A capsule button of the activity; the primary one is filled with the signal color.
struct MixedActionButton<Intent: AppIntent>: View {
    let intent: Intent
    let title: LocalizedStringKey
    let isPrimary: Bool

    var body: some View {
        Button(intent: intent) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isPrimary ? RunActivityStyle.accentInk : .white)
                .background(isPrimary ? RunActivityStyle.accent : .white.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The buttons: « Étape suivante » (« Terminer » on the last step) hidden while paused, and Pause or Resume. The advance button is
/// the filled one while running; Resume is when paused. Once every step is done, « Terminé » replaces them.
struct MixedActivityActions: View {
    let state: MixedActivityModel

    var body: some View {
        if state.showsControls {
            HStack(spacing: 8) {
                if state.showsAdvance {
                    MixedActionButton(intent: MixedAdvanceIntent(), title: state.isLastStep ? "Terminer" : "Étape suivante",
                                      isPrimary: true)
                }
                if state.isPaused {
                    MixedActionButton(intent: MixedResumeIntent(), title: "Reprendre", isPrimary: true)
                } else {
                    MixedActionButton(intent: MixedPauseIntent(), title: "Pause", isPrimary: false)
                }
            }
        } else if state.isFinished {
            Text(MixedActivityModel.finishedTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        } else {
            Text(RunActivityText.interruptedHint)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }
}

/// The Lock Screen: icon, step, step timer and total, what comes next, and the buttons.
struct MixedLockScreenView: View {
    let state: MixedActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "figure.run")
                    .font(.title2)
                    .foregroundStyle(RunActivityStyle.accent)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    MixedStepHeadline(state: state)
                    MixedNextLine(nextTitle: state.content.nextTitle)
                }
                Spacer(minLength: 8)
                MixedClockBlock(state: state, font: PulseFont.value(.largeTitle))
            }
            MixedActivityActions(state: state)
        }
        .padding(16)
        // The Live Activity's Lock Screen caps at 160 pt of height: beyond that, the buttons would be clipped.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// Leading side of the expanded Dynamic Island: the step.
struct MixedIslandLeading: View {
    let state: MixedActivityModel

    var body: some View {
        MixedStepHeadline(state: state)
            .sessionActivityDark()
    }
}

/// Trailing side of the expanded Dynamic Island: the step timer and the total.
struct MixedIslandTrailing: View {
    let state: MixedActivityModel

    var body: some View {
        MixedClockBlock(state: state, font: PulseFont.value(.title))
            .dynamicTypeSize(...DynamicTypeSize.large)
            .sessionActivityDark()
    }
}

/// Bottom of the expanded Dynamic Island: what comes next and the buttons.
struct MixedIslandBottom: View {
    let state: MixedActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MixedNextLine(nextTitle: state.content.nextTitle)
            MixedActivityActions(state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// Trailing side of the compact Dynamic Island: the step timer, or the icon of its paused or interrupted state.
struct MixedCompactTime: View {
    let state: MixedActivityModel

    var body: some View {
        Group {
            if let symbol = state.statusSymbol {
                Image(systemName: symbol)
                    .accessibilityLabel(state.isPaused ? RunActivityText.pausedTitle
                                        : state.isFinished ? MixedActivityModel.finishedTitle : RunActivityText.interruptedTitle)
            } else {
                MixedClockText(start: state.stepTimerStart, frozenSeconds: state.content.frozenStepSeconds)
                    .font(.caption.weight(.bold))
            }
        }
        .foregroundStyle(RunActivityStyle.accent)
        .multilineTextAlignment(.trailing)
        // A system timer does not shrink: past `large` it was cut to « 1:… » next to the island.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(maxWidth: 52, alignment: .trailing)
        .sessionActivityDark()
    }
}

/// The minimal Dynamic Island: the icon, or the pause or interruption icon.
struct MixedMinimalView: View {
    let state: MixedActivityModel

    var body: some View {
        Image(systemName: state.statusSymbol ?? "figure.run")
            .foregroundStyle(RunActivityStyle.accent)
            .accessibilityLabel(state.spokenLabel)
            .sessionActivityDark()
    }
}
