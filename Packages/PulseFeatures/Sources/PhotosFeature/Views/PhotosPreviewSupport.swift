#if DEBUG
import CoreGraphics
import ImageIO
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import UniformTypeIdentifiers

/// Session photos for the previews: an in-memory repository filled with plain images made on the fly.
@MainActor
enum PhotosPreviewSupport {
    /// An empty model, on an in-memory repository.
    static func emptyModel() -> SessionPhotosModel {
        let service = SessionPhotoService(repository: InMemorySessionPhotoRepository(), timeZone: .current, now: { Date() })
        return SessionPhotosModel(service: service, sessionID: UUID(), calendar: .current)
    }

    /// A model that fills itself with `count` photos as soon as it exists.
    static func model(count: Int) -> SessionPhotosModel {
        let model = emptyModel()
        Task { await seed(model, count: count) }
        return model
    }

    static func seed(_ model: SessionPhotosModel, count: Int) async {
        await model.add((0..<count).map { jpeg(hue: Double($0) / 6) })
    }

    /// A plain JPEG of `width` × `height` pixels (120 × 90 by default).
    static func jpeg(hue: Double, width: Int = 120, height: Int = 90) -> Data {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return Data() }
        context.setFillColor(CGColor(red: 0.3 + 0.4 * hue, green: 0.5, blue: 0.7 - 0.4 * hue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let output = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return Data()
        }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return output as Data
    }
}

/// Keeps the preview model in `@State`: it does not survive a recomputed body.
struct PhotosPreviewHost<Content: View>: View {
    @State private var model: SessionPhotosModel
    private let content: (SessionPhotosModel) -> Content

    init(count: Int, @ViewBuilder content: @escaping (SessionPhotosModel) -> Content) {
        _model = State(initialValue: PhotosPreviewSupport.model(count: count))
        self.content = content
    }

    var body: some View {
        content(model).background(PulsePalette.background)
    }
}
#endif
