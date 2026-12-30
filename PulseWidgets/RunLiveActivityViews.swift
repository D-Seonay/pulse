import AppIntents
import PulseDesignSystem
import PulseDomain
import PulseLiveActivity
import SwiftUI
import WidgetFeature

/// The run Live Activity's colors: a single signal color, the run's. The activity is always dark (black background):
/// the run color is fixed to its dark variant, like `SessionActivityStyle`.
enum RunActivityStyle {
    static let accent = Color(PulsePalette.runRGBA)
    static let accentInk = Color(PulsePalette.liveBackgroundRGBA)
}

/// The displayed state of the run activity: the identifier comes from the attributes, the rest from `ContentState`. A stale activity
/// out of pause (`staleDate` passed: no more updates, the app was killed) is « interrompue »: the time freezes on
/// the last update and the Pause button gives way to an invitation to open Pulse.
struct RunActivityModel {
    let sessionID: UUID
    let content: PulseRunAttributes.ContentState
    var isStale = false

    var title: String { content.title }
    var isPaused: Bool { content.isPaused }
    var isInterrupted: Bool { RunActivityText.isInterrupted(isStale: isStale, isPaused: isPaused) }

    /// The system timer starts from this date; `nil` when paused or interrupted (or without a date, to be safe): the frozen
    /// time is shown then.
    var timerStart: Date? { isPaused || isInterrupted ? nil : content.timerStart }

    var state: RunActivityState {
        RunActivityState(sessionID: sessionID, title: title, timerStart: content.timerStart,
                         frozenElapsedSeconds: content.frozenElapsedSeconds, distanceMeters: content.distanceMeters,
                         averagePaceSecondsPerKm: content.averagePaceSecondsPerKm, isPaused: isPaused, interval: interval)
    }

    /// The current block of a guided interval run, read back from `ContentState`'s flat fields as the app wrote them; `nil`
    /// for a free run.
    var interval: RunActivityInterval? {
        RunActivityIntervalFields(kind: content.intervalKind, repetition: content.intervalRepetition,
                                  repetitions: content.intervalRepetitions, seconds: content.intervalSeconds,
                                  meters: content.intervalMeters, endsAt: content.intervalEndsAt).interval(isPaused: isPaused)
    }

    /// « Effort 3/8 · 400 m »; the run's title without a guided interval.
    var headline: String { interval.map(RunActivityText.block) ?? title }

    var distanceText: String { RunActivityText.distance(content.distanceMeters) }
    var paceText: String { RunActivityText.pace(content.averagePaceSecondsPerKm) }

    /// What VoiceOver reads for the title, the distance and the pace; the system timer reads the running time itself.
    var spokenLabel: String { RunActivityText.accessibilityLabel(state, isInterrupted: isInterrupted) }

    /// « En pause » or « Interrompue », under the frozen time; `nil` when the run is going.
    var statusTitle: String? {
        if isPaused { return RunActivityText.pausedTitle }
        return isInterrupted ? RunActivityText.interruptedTitle : nil
    }

    /// The icon of the compact and minimal Dynamic Island when the time is frozen; `nil` when the run is going.
    var statusSymbol: String? {
        if isPaused { return "pause.fill" }
        return isInterrupted ? "exclamationmark.triangle.fill" : nil
    }
}

/// The run's time: system timer while running, frozen time when paused.
struct RunClockText: View {
    let state: RunActivityModel

    var body: some View {
        Group {
            if let timerStart = state.timerStart {
                Text(timerInterval: timerStart...Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            } else {
                Text(RunActivityText.elapsed(seconds: state.content.frozenElapsedSeconds))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// The Pause or Resume button. Resume is the filled button: it is the action to take when the run is stopped.
struct RunToggleButton: View {
    let isPaused: Bool

    var body: some View {
        if isPaused {
            button(intent: RunResumeIntent(), title: RunActivityText.resumeTitle, label: RunActivityText.resumeLabel, isPrimary: true)
        } else {
            button(intent: RunPauseIntent(), title: RunActivityText.pauseTitle, label: RunActivityText.pauseLabel, isPrimary: false)
        }
    }

    private func button<Intent: AppIntent>(intent: Intent, title: String, label: String, isPrimary: Bool) -> some View {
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
        .accessibilityLabel(label)
    }
}

/// « En pause » or « Interrompue », under the frozen time.
struct RunStatusBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(RunActivityStyle.accent)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}

/// The title, the distance and the pace, read as a single unit by VoiceOver.
struct RunTitleAndMetrics: View {
    let state: RunActivityModel
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack(spacing: 6) {
                Text(state.headline)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !state.isInterrupted, let endsAt = state.interval?.endsAt {
                    // The countdown of the timed block, kept by the system between two updates.
                    Text(timerInterval: min(Date.now, endsAt)...endsAt, countsDown: true, showsHours: false)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(RunActivityStyle.accent)
                        .lineLimit(1)
                        .frame(maxWidth: 56, alignment: .leading)
                }
            }
            Text(verbatim: "\(state.distanceText) · \(state.paceText)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.spokenLabel)
    }
}

/// The time and, when paused or interrupted, its state below: a single element for VoiceOver when the time is frozen (it is already
/// in the metrics label), the system timer when running.
struct RunClockBlock: View {
    let state: RunActivityModel
    let font: Font

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            RunClockText(state: state)
                .font(font)
                .foregroundStyle(RunActivityStyle.accent)
                .accessibilityHidden(state.statusTitle != nil)
            if let title = state.statusTitle {
                RunStatusBadge(title: title)
            }
        }
    }
}

/// Under an interrupted activity, in place of the button: nothing records the run anymore, Pulse picks it up at launch.
struct RunInterruptedHint: View {
    var body: some View {
        Text(RunActivityText.interruptedHint)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// The Pause or Resume button; when interrupted, the invitation to open Pulse.
struct RunActivityAction: View {
    let state: RunActivityModel

    var body: some View {
        if state.isInterrupted {
            RunInterruptedHint()
        } else {
            RunToggleButton(isPaused: state.isPaused)
        }
    }
}

/// The Lock Screen: icon, title, distance and pace, time, and the Pause or Resume button.
struct RunLockScreenView: View {
    let state: RunActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "figure.run")
                    .font(.title2)
                    .foregroundStyle(RunActivityStyle.accent)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                RunTitleAndMetrics(state: state, spacing: 4)
                Spacer(minLength: 8)
                RunClockBlock(state: state, font: PulseFont.value(.largeTitle))
            }
            RunActivityAction(state: state)
        }
        .padding(16)
        // The Live Activity's Lock Screen caps at 160 pt of height: beyond that, the button would be clipped.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// Leading side of the expanded Dynamic Island: the run's icon.
struct RunIslandLeading: View {
    var body: some View {
        Image(systemName: "figure.run")
            .font(.title3)
            .foregroundStyle(RunActivityStyle.accent)
            .accessibilityHidden(true)
            .sessionActivityDark()
    }
}

/// Trailing side of the expanded Dynamic Island: the time, and its paused or interrupted state.
struct RunIslandTrailing: View {
    let state: RunActivityModel

    var body: some View {
        RunClockBlock(state: state, font: PulseFont.value(.title))
            .dynamicTypeSize(...DynamicTypeSize.large)
            .sessionActivityDark()
    }
}

/// Bottom of the expanded Dynamic Island: title, distance, pace and the button.
struct RunIslandBottom: View {
    let state: RunActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RunTitleAndMetrics(state: state, spacing: 2)
            RunActivityAction(state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// Trailing side of the compact Dynamic Island: the time, or the icon of its paused or interrupted state.
struct RunCompactTime: View {
    let state: RunActivityModel

    var body: some View {
        Group {
            if let symbol = state.statusSymbol {
                Image(systemName: symbol)
                    .accessibilityLabel(state.statusTitle ?? "")
            } else {
                RunClockText(state: state)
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

/// The minimal Dynamic Island: the run's icon, or the pause or interruption icon.
struct RunMinimalView: View {
    let state: RunActivityModel

    var body: some View {
        Image(systemName: state.statusSymbol ?? "figure.run")
            .foregroundStyle(RunActivityStyle.accent)
            .accessibilityLabel(state.spokenLabel)
            .sessionActivityDark()
    }
}
