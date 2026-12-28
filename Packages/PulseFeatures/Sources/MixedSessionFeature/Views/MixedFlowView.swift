import PulseDesignSystem
import SwiftUI

/// The full screen of the mixed day, which the app presents: the start screen, the running screen, then the recap, depending
/// on the model's phase.
public struct MixedFlowView: View {
    private let coordinator: MixedCoordinator

    public init(coordinator: MixedCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        NavigationStack {
            if let model = coordinator.model {
                switch model.phase {
                case .start(let launch):
                    MixedStartView(model: model, title: launch.title)
                case .running:
                    MixedRunningView(model: model)
                case .recap(let recap):
                    MixedRecapView(model: recap)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .pulseScreenBackground(aura: 0.5)
            }
        }
    }
}

/// The error message of a mixed-day screen, under its content, in the signal colour. Nothing without a message.
struct MixedErrorLine: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(PulsePalette.signal)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    /// Anchors the buttons of a mixed-day screen under the scrolling content, under the thumb. `opaque` puts the screen
    /// background behind them when the content must not show through (the recap's note field).
    func mixedActionBar(opaque: Bool = false, @ViewBuilder _ actions: () -> some View) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            actions()
                .padding(.horizontal, PulseMetrics.spacing)
                .padding(.vertical, 8)
                .background(opaque ? PulsePalette.background : Color.clear)
        }
    }
}

/// The accessibility identifiers of the mixed-day screens, for the UI tests.
enum MixedIdentifiers {
    static let startButton = "mixed.start"
    static let cancelButton = "mixed.cancel"
    static let loadPrefix = "mixed.load."
    static let advanceButton = "mixed.advance"
    static let undoButton = "mixed.undo"
    static let pauseButton = "mixed.pause"
    static let stopButton = "mixed.stop"
    static let minimizeButton = "mixed.minimize"
    static let recapFinish = "mixed.recap.finish"
    static let effortPrefix = "mixed.recap.rpe."
    static let effortUnset = "mixed.recap.rpe.unset"
}
