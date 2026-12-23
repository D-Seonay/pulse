import PhotosUI
import PulseDesignSystem
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The add menu: « Prendre une photo » if the device exists (« Autoriser l'appareil photo dans Réglages » if it is denied) and
/// « Choisir dans Photos », whose system picker needs no permission. The add runs in a `Task`: it blocks
/// nothing, input and the rest timer continue.
struct AddPhotoMenu<Label: View>: View {
    let model: SessionPhotosModel
    let cameraState: CameraAccess.State
    @ViewBuilder let label: () -> Label
    @State private var showsCamera = false
    @State private var showsPicker = false
    @State private var selection: [PhotosPickerItem] = []
    @Environment(\.openURL) private var openURL

    var body: some View {
        Menu {
            cameraItem
            Button(PhotoText.chooseFromLibrary, systemImage: "photo.on.rectangle") { showsPicker = true }
        } label: {
            label()
        }
        .photosPicker(isPresented: $showsPicker, selection: $selection, maxSelectionCount: max(1, model.remainingSlots),
                      matching: .images)
        .onChange(of: selection) { _, items in importItems(items) }
        .cameraCover(isPresented: $showsCamera) { loader in Task { await model.add(loading: [loader]) } }
    }

    @ViewBuilder
    private var cameraItem: some View {
        switch cameraState {
        case .available:
            Button(PhotoText.takePhoto, systemImage: "camera") { showsCamera = true }
        case .denied:
            Button(PhotoText.allowCamera, systemImage: "gearshape") { openSettings() }
        case .unavailable:
            EmptyView()
        }
    }

    private func openSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        #endif
    }

    /// Passes the chosen images to the model as loaders: the « en cours » state starts right away, and the originals are
    /// read one by one (an iCloud original can take seconds). An image that fails to load returns `nil`: the model
    /// reports it as unreadable.
    private func importItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        selection = []
        let loaders: [@Sendable () async -> Data?] = items.map { item in
            { try? await item.loadTransferable(type: Data.self) }
        }
        Task { await model.add(loading: loaders) }
    }
}

private struct CameraStateTracking: ViewModifier {
    @Binding var state: CameraAccess.State
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { state = CameraAccess.current() }
            // Back from Settings, the permission may have changed.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { state = CameraAccess.current() }
            }
    }
}

extension View {
    /// Keeps `state` up to date: on appearing and on returning to the app.
    func trackingCameraState(_ state: Binding<CameraAccess.State>) -> some View {
        modifier(CameraStateTracking(state: state))
    }
}
