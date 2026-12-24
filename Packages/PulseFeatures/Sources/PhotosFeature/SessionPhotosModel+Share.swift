import Foundation
import PulseDesignSystem

extension SessionPhotosModel {
    /// The photos of the session offered as the share card background, in order, those whose thumbnail is read. The full image is
    /// only read if it is chosen.
    public var shareCardPhotos: [ShareCardPhoto] {
        photos.compactMap { photo in
            guard let thumbnail = thumbnails[photo.id] else { return nil }
            let id = photo.id
            return ShareCardPhoto(id: id, thumbnail: thumbnail) { [weak self] in await self?.image(of: id) }
        }
    }
}
