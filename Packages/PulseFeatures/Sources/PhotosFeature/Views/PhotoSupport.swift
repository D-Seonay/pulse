import PulseDesignSystem
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Image {
    /// The image decoded from bytes (JPEG); `nil` if the bytes are not an image.
    init?(photoData data: Data) {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return nil }
        self.init(uiImage: image)
        #elseif canImport(AppKit)
        guard let image = NSImage(data: data) else { return nil }
        self.init(nsImage: image)
        #else
        return nil
        #endif
    }
}

/// A square thumbnail: the image fills the cell, cropped at the center; without an image, a neutral background. With `photoID` and
/// `cache`, the thumbnail is decoded only once (lists); without them, it is decoded on each pass (a preview alone on screen).
/// `aspectRatio` is width over height: 3/4 for body photos, so a full-length shot keeps its head and feet.
struct PhotoSquare: View {
    let data: Data?
    var photoID: UUID?
    var cache: DecodedPhotoCache?
    var aspectRatio: CGFloat = 1

    private var image: Image? {
        guard let data else { return nil }
        if let photoID, let cache { return cache.image(for: photoID, data: data) }
        return Image(photoData: data)
    }

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill()
                } else {
                    PulsePalette.surface2
                        .overlay { Image(systemName: "photo").foregroundStyle(PulsePalette.muted) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
                    .strokeBorder(PulsePalette.line, lineWidth: 1)
            }
            .contentShape(Rectangle())
    }
}

private struct PhotoAnnouncements: ViewModifier {
    let model: SessionPhotosModel

    func body(content: Content) -> some View {
        content
            // The counter changes with each announcement: two « Photo ajoutée » in a row are spoken twice.
            .onChange(of: model.announcementSerial) {
                if let text = model.announcement { PulseAnnouncement.post(text) }
            }
            .pulseAnnounceError(model.errorMessage)
    }
}

extension View {
    /// Posts the model announcements (« Photo ajoutée », « Photo supprimée ») and its errors. To set once per screen: the
    /// Photos section or the live session button, not both.
    func photoAnnouncements(_ model: SessionPhotosModel) -> some View {
        modifier(PhotoAnnouncements(model: model))
    }

    /// The full screen viewer (a sheet on Mac, where full screen does not exist).
    @ViewBuilder
    func photoViewerCover<Item: Identifiable>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> some View) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }
}
