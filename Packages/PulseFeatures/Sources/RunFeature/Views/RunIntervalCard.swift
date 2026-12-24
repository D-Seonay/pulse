import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The current block of guided intervals: its name (« Effort 3/8 »), its length, what is left of it (countdown refreshed
/// every second for a timed block, remaining meters for a distance block), the next block and « Bloc suivant ». On
/// pause, the countdown is frozen and « Bloc suivant » is disabled. Once the intervals are done: « Fractionné terminé ».
/// « Bloc suivant » asks for confirmation: touched by mistake while running, it cannot be undone (issue #330).
struct RunIntervalCard: View {
    let snapshot: RunSnapshot
    let progress: IntervalProgress
    /// « Bloc suivant », with the index of the displayed block: the service ignores the gesture if that block just ended.
    let skip: (Int) -> Void
    /// The block that « Bloc suivant » offers to end, while the confirmation is up.
    @State private var skipping: IntervalSpan?

    var body: some View {
        ObsidianCard {
            if let current = progress.current {
                running(current)
            } else {
                Text(String(localized: "Fractionné terminé", bundle: .module))
                    .font(PulseFont.title(.title3))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .accessibilityIdentifier(RunIdentifiers.intervalCard)
        .confirmationDialog(String(localized: "Passer au bloc suivant ?", bundle: .module), isPresented: isConfirmingSkip,
                            titleVisibility: .visible, presenting: skipping) { span in
            // Paused during the confirmation: « Bloc suivant » has no effect, like its disabled button.
            Button(String(localized: "Bloc suivant", bundle: .module)) { if !snapshot.isPaused { skip(span.index) } }
        } message: { span in
            Text(RunText.intervalSkipMessage(PulseIntervalText.title(span.block, repetitions: progress.repetitions)))
        }
    }

    private var isConfirmingSkip: Binding<Bool> {
        Binding(get: { skipping != nil }, set: { if !$0 { skipping = nil } })
    }

    private func running(_ current: IntervalSpan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.periodic(from: snapshot.startedAt, by: 1)) { context in
                let moving = snapshot.isPaused ? snapshot.movingSeconds
                    : RunClock.movingSeconds(from: snapshot.startedAt, pauses: snapshot.pauses, at: context.date)
                block(current, moving: moving)
            }
            if let next = progress.next {
                Text(RunText.intervalNext(next, repetitions: progress.repetitions))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(RunText.intervalNextSpoken(next, repetitions: progress.repetitions))
            }
            Button {
                skipping = current
            } label: {
                Label(String(localized: "Bloc suivant", bundle: .module), systemImage: "forward.end.fill")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(snapshot.isPaused)
            .accessibilityHint(String(localized: "Termine le bloc en cours maintenant", bundle: .module))
            .accessibilityIdentifier(RunIdentifiers.nextBlockButton)
        }
    }

    private func block(_ current: IntervalSpan, moving: Double) -> some View {
        let title = PulseIntervalText.title(current.block, repetitions: progress.repetitions)
        let remaining = RunText.intervalRemaining(progress, movingSeconds: moving)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(PulseFont.title(.title2))
                    .foregroundStyle(current.block.kind == .effort ? PulsePalette.run : PulsePalette.text)
                Text(PulseIntervalText.length(current.block.length))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
            Spacer(minLength: 8)
            if let remaining {
                Text(remaining)
                    .font(PulseFont.value(.title))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Bloc en cours", bundle: .module))
        .accessibilityValue(Self.spoken(current, remaining: RunText.intervalRemainingSpoken(progress, movingSeconds: moving),
                                        repetitions: progress.repetitions))
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// « Effort 3 sur 8, 400 mètres, reste 120 mètres ».
    static func spoken(_ current: IntervalSpan, remaining: String?, repetitions: Int) -> String {
        let parts = [PulseIntervalText.titleSpoken(current.block, repetitions: repetitions),
                     PulseIntervalText.lengthSpoken(current.block.length), remaining].compactMap { $0 }
        return parts.joined(separator: ", ")
    }
}
