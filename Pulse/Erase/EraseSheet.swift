import SwiftUI

/// The full deletion sheet of « Mes données »: it keeps its model from one screen update to the next, so that a refresh during the
/// deletion does not restart the button or clear the failure message.
struct EraseSheet: View {
    @State private var model: DataDebugModel
    private let onErased: () async -> Void

    /// `onErased` fires once everything is deleted and the sheet closed. Only deletion failures are shown there.
    init(dependencies: AppDependencies, onErased: @escaping () async -> Void) {
        _model = State(initialValue: DataDebugModel(dependencies: dependencies, showsStoreError: false))
        self.onErased = onErased
    }

    var body: some View {
        EraseConfirmationView(model: model, onErased: onErased)
    }
}
