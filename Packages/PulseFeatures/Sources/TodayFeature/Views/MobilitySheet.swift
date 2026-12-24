import PulseDesignSystem
import SwiftUI

#if os(iOS)
import UIKit
#endif

/// The « 20 min de mobilité » sheet: a pausable timer, five instructions, and the note that nothing is recorded.
///
/// The timer reads the wall clock (`Date.now` on touch, the `TimelineView` date): a clock fixed by `-PulseNow`
/// would freeze the countdown. This is UI, all the logic stays in `MobilityTimer`.
public struct MobilitySheet: View {
    @State private var timer = MobilityTimer()
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize: CGFloat = 72
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init() {}

    public var body: some View {
        ZStack {
            PulsePalette.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: PulseMetrics.spacing) {
                    Text(String(localized: "20 min de mobilité", bundle: .module))
                        .font(PulseFont.title(.title))
                        .foregroundStyle(PulsePalette.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    clock
                    guide
                    Text(Self.notRecordedNote)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Fermer", bundle: .module)) { dismiss() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(PulseMetrics.spacing)
            }
        }
        // A swipe does not close the sheet during the countdown: only « Fermer » does. The screen stays on while it runs.
        .interactiveDismissDisabled(timer.isRunning)
        .onChange(of: timer.isRunning) { _, running in Self.keepScreenAwake(running) }
        .onDisappear { Self.keepScreenAwake(false) }
    }

    /// Prevents (or allows) the screen from sleeping. No effect outside iOS.
    private static func keepScreenAwake(_ awake: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = awake
        #endif
    }

    /// The timer reached the end (or « Terminer »): it moves to finished, which allows sleep and swipe again, and the
    /// phone vibrates.
    private func timerDidEnd() {
        timer.finish()
        PulseHaptics.restEnded()
    }

    private static var notRecordedNote: String {
        String(localized: "Rien n'est enregistré : la mobilité ne compte ni dans la charge ni dans ta série.", bundle: .module)
    }

    // MARK: - Timer

    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer.remaining(at: context.date)
            let isOver = timer.isOver(at: context.date)
            ObsidianCard {
                VStack(spacing: 14) {
                    Text(MobilityTimer.clockText(remaining))
                        .font(PulseFont.score(size: digitSize * 1.3))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityLabel(Self.spokenText(remaining))
                        // The countdown changes every second: VoiceOver does not read it again by itself.
                        .accessibilityAddTraits(.updatesFrequently)
                    if isOver {
                        Text(String(localized: "Mobilité terminée", bundle: .module))
                            .font(.headline)
                            .foregroundStyle(PulsePalette.text2)
                    } else {
                        controls
                    }
                }
                .frame(maxWidth: .infinity)
            }
            // The timer reaches zero (or « Terminer ») under the focus: we say it.
            .pulseAnnounce(Self.finishedAnnouncement(isOver: isOver))
            .onChange(of: isOver) { _, over in
                if over { timerDidEnd() }
            }
        }
    }

    /// « Mobilité terminée » when the timer reached the end; `nil` while it runs.
    nonisolated static func finishedAnnouncement(isOver: Bool) -> String? {
        isOver ? String(localized: "Mobilité terminée", bundle: .module) : nil
    }

    @ViewBuilder
    private var controls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            switch timer.phase {
            case .ready:
                Button(String(localized: "Démarrer", bundle: .module)) { timer.start(at: .now) }
                    .buttonStyle(PrimaryButtonStyle())
            case .running:
                Button(String(localized: "Pause", bundle: .module)) { timer.pause(at: .now) }
                    .buttonStyle(PrimaryButtonStyle())
                finishButton
            case .paused:
                Button(String(localized: "Reprendre", bundle: .module)) { timer.start(at: .now) }
                    .buttonStyle(PrimaryButtonStyle())
                finishButton
            case .finished:
                EmptyView()
            }
        }
    }

    private var finishButton: some View {
        Button(String(localized: "Terminer", bundle: .module)) { timer.finish() }
            .buttonStyle(SecondaryButtonStyle())
    }

    /// « Temps restant 18 minutes 55 », « Temps restant 1 minute », « Temps restant 45 secondes »: the duration spoken by
    /// `PulseSpoken`, singular up to 1.
    static func spokenText(_ remaining: TimeInterval) -> String {
        let duration = PulseSpoken.duration(seconds: Int(max(0, remaining).rounded(.up)))
        return String(localized: "Temps restant \(duration)", bundle: .module)
    }

    // MARK: - Instructions

    private var guide: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(MobilityGuide.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(PulsePalette.muted)
                            .frame(minWidth: 18)
                            .accessibilityHidden(true)
                        Text(step)
                            .font(.body)
                            .foregroundStyle(PulsePalette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

#Preview("Mobility") {
    MobilitySheet()
}

#Preview("Mobility, accessibility 3") {
    MobilitySheet()
        .dynamicTypeSize(.accessibility3)
}
