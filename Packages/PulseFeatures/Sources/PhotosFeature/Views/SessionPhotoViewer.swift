import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The full screen viewer: you swipe from one photo to the next, share the image alone (the system share sheet) and
/// delete with confirmation. Closing returns to the section.
struct SessionPhotoViewer: View {
    let model: SessionPhotosModel
    @State private var currentID: UUID
    @State private var loaded: [UUID: LoadedPhoto] = [:]
    /// The photos whose image cannot be read: a neutral background in place of the loading circle.
    @State private var failed: Set<UUID> = []
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    init(model: SessionPhotosModel, startingAt photoID: UUID) {
        self.model = model
        _currentID = State(initialValue: photoID)
    }

    var body: some View {
        NavigationStack {
            pages
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PulsePalette.background.ignoresSafeArea())
                .navigationTitle(PhotoText.sectionTitle)
                .pulseInlineTitle()
                .toolbar { toolbar }
                .confirmationDialog(PhotoText.deleteTitle, isPresented: $confirmsDelete, titleVisibility: .visible) {
                    Button(PhotoText.delete, role: .destructive) { deleteCurrent() }
                    Button(PhotoText.cancel, role: .cancel) {}
                } message: {
                    Text(PhotoText.deleteMessage)
                }
        }
        .onChange(of: model.photos.isEmpty) { _, isEmpty in
            if isEmpty { dismiss() }
        }
    }

    @ViewBuilder
    private var pages: some View {
        #if os(iOS)
        TabView(selection: $currentID) {
            ForEach(model.photos) { photo in
                page(photo).tag(photo.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        // The white dots disappear on the light background around a portrait photo: they get their dark capsule.
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        #else
        if let photo = model.photos.first(where: { $0.id == currentID }) { page(photo) }
        #endif
    }

    private func page(_ photo: SessionPhoto) -> some View {
        Group {
            if let image = loaded[photo.id]?.image {
                image.resizable().scaledToFit()
            } else if failed.contains(photo.id) {
                PhotoSquare(data: nil).padding(PulseMetrics.spacing)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spokenLabel(of: photo))
        .accessibilityAddTraits(.isImage)
        .task(id: photo.id) { await load(photo.id) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(PhotoText.close) { dismiss() }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if let photo = loaded[currentID] {
                ShareLink(item: photo.shared, preview: SharePreview(PhotoText.share, image: photo.image)) {
                    Label(PhotoText.share, systemImage: "square.and.arrow.up")
                }
            }
            Button(role: .destructive) { confirmsDelete = true } label: {
                Label(PhotoText.delete, systemImage: "trash")
            }
        }
    }

    private func load(_ photoID: UUID) async {
        guard loaded[photoID] == nil else { return }
        failed.remove(photoID)
        guard let data = await model.image(of: photoID), let image = Image(photoData: data) else {
            failed.insert(photoID)
            return
        }
        loaded[photoID] = LoadedPhoto(image: image, shared: SharedPhoto(data: data))
    }

    /// Deletes the displayed photo; the pager moves to its neighbor, or the viewer closes when it was the last one.
    private func deleteCurrent() {
        let photos = model.photos
        guard let index = photos.firstIndex(where: { $0.id == currentID }) else { return }
        let removed = currentID
        let neighbour = photos.indices.contains(index + 1) ? photos[index + 1].id : (index > 0 ? photos[index - 1].id : nil)
        Task {
            if let neighbour { currentID = neighbour }
            await model.delete(removed)
            loaded[removed] = nil
        }
    }
}

/// A decoded image and its bytes, ready to share.
private struct LoadedPhoto {
    let image: Image
    let shared: SharedPhoto
}

/// The image alone, as JPEG: the bytes already kept (without metadata), without new re-encoding.
struct SharedPhoto: Transferable, Sendable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }
    }
}

#if DEBUG
/// The viewer on three photos: the model fills before the view opens.
private struct ViewerPreview: View {
    @State private var model = PhotosPreviewSupport.emptyModel()
    @State private var firstID: UUID?

    var body: some View {
        Group {
            if let firstID {
                SessionPhotoViewer(model: model, startingAt: firstID)
            } else {
                ProgressView()
            }
        }
        .task {
            await PhotosPreviewSupport.seed(model, count: 3)
            firstID = model.photos.first?.id
        }
    }
}

#Preview("Viewer") {
    ViewerPreview()
}

#Preview("Viewer, accessibility 3") {
    ViewerPreview()
        .dynamicTypeSize(.accessibility3)
}
#endif
