import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The bottom of the running screen, under the thumb: the small pause button and the « Annuler » chip on one line, then the
/// full-width « Étape suivante » (disabled while paused, as in intervals).
struct MixedRunningControls: View {
    let model: MixedModel
    /// Tall enough to be hit without aiming, out of breath.
    static let advanceHeight: CGFloat = 88

    var body: some View {
        VStack(spacing: PulseSpacing.sm) {
            HStack(spacing: PulseSpacing.sm) {
                pauseButton
                Spacer(minLength: 0)
                if model.showsUndo { undoChip.pulseTransition(.opacity.combined(with: .scale(scale: 0.9))) }
            }
            advanceButton
        }
        .pulseAnimation(.easeOut(duration: 0.2), value: model.showsUndo)
    }

    private var advanceButton: some View {
        Button {
            Task { await model.advance() }
        } label: {
            Text(model.advanceTitle)
                .font(PulseFont.title(.title2, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: Self.advanceHeight)
        }
        .buttonStyle(MixedAdvanceButtonStyle())
        .disabled(model.isPaused || model.isBusy)
        .accessibilityHint(model.isPaused ? String(localized: "Reprends la séance pour passer à l'étape suivante", bundle: .module)
                           : "")
        .accessibilityIdentifier(MixedIdentifiers.advanceButton)
    }

    private var undoChip: some View {
        Button {
            Task { await model.undo() }
        } label: {
            Label(String(localized: "Annuler", bundle: .module), systemImage: "arrow.uturn.backward")
        }
        .buttonStyle(PillButtonStyle())
        .accessibilityLabel(String(localized: "Annuler la dernière étape", bundle: .module))
        .accessibilityIdentifier(MixedIdentifiers.undoButton)
    }

    private var pauseButton: some View {
        Button {
            Task { model.isPaused ? await model.resume() : await model.pause() }
        } label: {
            Label(model.isPaused ? String(localized: "Reprendre", bundle: .module) : String(localized: "Pause", bundle: .module),
                  systemImage: model.isPaused ? "play.fill" : "pause.fill")
        }
        .buttonStyle(PillButtonStyle())
        .disabled(model.isFinishing)
        .accessibilityLabel(model.isPaused ? String(localized: "Reprendre la séance", bundle: .module)
                            : String(localized: "Mettre la séance en pause", bundle: .module))
        .accessibilityIdentifier(MixedIdentifiers.pauseButton)
    }
}

/// The big « Étape suivante »: a solid rounded slab in the theme accent, larger than a primary button. The haptic comes from
/// the model when the step changes, so the press itself only sinks.
private struct MixedAdvanceButtonStyle: ButtonStyle {
    @Environment(\.pulseTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let palette = PulsePalette.accent(for: theme)
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous)
        configuration.label
            .foregroundStyle(Color(palette.accentInk))
            .multilineTextAlignment(.center)
            .background(Color(palette.accent), in: shape)
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : PulseMetrics.disabledOpacity)
            .pulseAnimation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
