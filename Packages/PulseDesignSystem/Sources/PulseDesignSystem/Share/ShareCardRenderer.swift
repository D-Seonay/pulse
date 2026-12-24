import CoreGraphics
import CoreTransferable
import Foundation
import ImageIO
import PulseDomain
import SwiftUI
import UniformTypeIdentifiers

/// The shared image: the PNG of the card and the name of its file. The apps in the share sheet (Instagram, WhatsApp,
/// Photos…) receive it as an image.
public struct ShareCardImage: Transferable, Sendable {
    public let png: Data
    public let fileName: String

    public init(png: Data, fileName: String) {
        self.png = png
        self.fileName = fileName
    }

    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName { $0.fileName }
    }
}

/// Renders the card as an image, 1,080 pixels wide. The card is drawn off screen: the theme and the profile figure are
/// passed by hand, the screen environment does not reach it.
@MainActor
public enum ShareCardRenderer {
    public static func cgImage(content: ShareCardContent, format: ShareCardFormat, photo: CGImage? = nil, theme: Theme = .amber,
                               figure: MuscleMapFigure = .female) -> CGImage? {
        let card = ShareCardView(content: content, format: format, photo: photo)
            .environment(\.pulseTheme, theme)
            .environment(\.muscleMapFigure, figure)
        let renderer = ImageRenderer(content: card)
        renderer.scale = ShareCardFormat.scale
        renderer.proposedSize = ProposedViewSize(format.size)
        renderer.isOpaque = true
        return renderer.cgImage
    }

    /// The image without a background (a sticker to paste on one's own photo in a story): the card content in shadowed white
    /// ink, on transparent, 1,080 pixels wide and as tall as its content.
    public static func stickerImage(content: ShareCardContent, theme: Theme = .amber,
                                    figure: MuscleMapFigure = .female) -> CGImage? {
        let sticker = ShareCardView(content: content, format: .story, isSticker: true)
            .environment(\.pulseTheme, theme)
            .environment(\.muscleMapFigure, figure)
        let renderer = ImageRenderer(content: sticker)
        renderer.scale = ShareCardFormat.scale
        renderer.proposedSize = ProposedViewSize(width: ShareCardFormat.story.size.width, height: nil)
        renderer.isOpaque = false
        return renderer.cgImage
    }

    /// The photo of a card background, read from its JPEG, rotated upright by its orientation and scaled to `maxPixelSize`
    /// pixels on its long side (enough for 1,920 pixels high); `nil` if the data is not an image.
    nonisolated public static func photo(from data: Data, maxPixelSize: Int = 2_048) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The PNG of `image`; `nil` if ImageIO cannot write it.
    nonisolated public static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
