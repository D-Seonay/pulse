import PulseDesignSystem
import SwiftUI

/// The camera icon in the live session header, with the number of photos as a badge. A tap offers « Prendre une photo »
/// or « Choisir dans Photos »; at 6 photos, it is grayed out. It posts the model announcements: do not put it with a
/// `SessionPhotosSection` on the same screen.
public struct LiveCameraButton: View {
    private let model: SessionPhotosModel
    @State private var cameraState = CameraAccess.current()

    public init(model: SessionPhotosModel) {
        self.model = model
    }

    public var body: some View {
        AddPhotoMenu(model: model, cameraState: cameraState) {
            IconChip(systemName: "camera", size: 44)
                .overlay(alignment: .topTrailing) { badge }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(!model.canAdd)
        .accessibilityLabel(PhotoText.liveButtonLabel(count: model.photos.count))
        .trackingCameraState($cameraState)
        .photoAnnouncements(model)
        .task { await model.load() }
    }

    @ViewBuilder
    private var badge: some View {
        if !model.photos.isEmpty {
            Text("\(model.photos.count)")
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundStyle(PulsePalette.page)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(PulsePalette.ink, in: Capsule())
                .offset(x: 4, y: -4)
                .accessibilityHidden(true)
        }
    }
}

#if DEBUG
#Preview("Photo button, 0 photos") {
    PhotosPreviewHost(count: 0) { LiveCameraButton(model: $0).padding() }
}

#Preview("Photo button, 6 photos") {
    PhotosPreviewHost(count: 6) { LiveCameraButton(model: $0).padding() }
}

#Preview("Photo button, 0 photos, accessibility 3") {
    PhotosPreviewHost(count: 0) { LiveCameraButton(model: $0).padding() }
        .dynamicTypeSize(.accessibility3)
}

#Preview("Photo button, 6 photos, accessibility 3") {
    PhotosPreviewHost(count: 6) { LiveCameraButton(model: $0).padding() }
        .dynamicTypeSize(.accessibility3)
}
#endif
