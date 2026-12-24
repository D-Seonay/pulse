import PulseDesignSystem
import SwiftUI

/// The full screen of the run, which the app presents: the start, the run, then the recap, depending on the model's step. The location
/// accuracy is read again on opening and on return to the app, after a visit to the settings.
public struct RunFlowView: View {
    private let model: RunModel
    @Environment(\.scenePhase) private var scenePhase

    public init(model: RunModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            switch model.phase {
            case .start(let launch):
                RunStartView(model: model, launch: launch)
            case .running:
                RunView(model: model)
            case .recap(let recap):
                RunRecapView(model: recap, calendar: model.calendar)
            }
        }
        .task { await model.refreshLocationAccuracy() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshLocationAccuracy() } }
        }
    }
}
