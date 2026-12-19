import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le bloc en cours d'un fractionné guidé : son nom (« Effort 3/8 »), sa longueur, ce qu'il en reste (compte à rebours rafraîchi
/// chaque seconde pour un bloc en temps, mètres restants pour un bloc en distance), le bloc suivant et « Bloc suivant ». En
/// pause, le compte à rebours est figé et « Bloc suivant » est désactivé. Une fois le fractionné terminé : « Fractionné terminé ».
/// « Bloc suivant » demande une confirmation : touché par erreur en courant, il ne se défait pas (issue #330).
struct RunIntervalCard: View {
    let snapshot: RunSnapshot
    let progress: IntervalProgress
    /// « Bloc suivant », avec le rang du bloc affiché : le service ignore le geste si ce bloc vient de finir.
    let skip: (Int) -> Void
    /// Le bloc que « Bloc suivant » propose de terminer, le temps de la confirmation.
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
            // Mis en pause pendant la confirmation : « Bloc suivant » reste sans effet, comme son bouton désactivé.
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
