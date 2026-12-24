import CoreGraphics
import Foundation
import ImageIO
import PulseDomain
import UniformTypeIdentifiers

/// A photo ready to store: image and thumbnail without metadata, plus the capture date read before cleaning.
public struct ProcessedPhoto: Sendable, Equatable {
    public var image: PhotoImage
    public var capturedAt: Date?

    public init(image: PhotoImage, capturedAt: Date?) {
        self.image = image
        self.capturedAt = capturedAt
    }
}

public enum PhotoProcessingError: Error, Equatable {
    /// The data is not an image that ImageIO can read.
    case unreadable
    /// The image was read, but re-encoding it to JPEG failed.
    case encodingFailed
}

/// Processes every photo before storage: straightened by the EXIF orientation, shrunk, re-encoded to JPEG **with no metadata at
/// all** (no GPS, no EXIF, no TIFF). The source's properties are never copied to the output.
public enum PhotoProcessor {
    public static let longSide = 2048
    public static let thumbnailLongSide = 400
    public static let quality = 0.8

    /// Straightens by the EXIF orientation, shrinks, re-encodes to JPEG with no metadata at all. `capturedAt` comes from
    /// `DateTimeOriginal`, read in `timeZone` (EXIF has no time zone).
    public static func process(_ data: Data, timeZone: TimeZone) throws -> ProcessedPhoto {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else {
            throw PhotoProcessingError.unreadable
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let full = try encodedJPEG(from: source, longSide: longSide, properties: properties)
        let thumbnail = try encodedJPEG(from: source, longSide: thumbnailLongSide, properties: properties)
        return ProcessedPhoto(image: PhotoImage(image: full, thumbnail: thumbnail),
                              capturedAt: captureDate(in: properties, timeZone: timeZone))
    }

    /// Straightens and shrinks the image to the requested long side (never enlarging), then encodes it to JPEG.
    private static func encodedJPEG(from source: CGImageSource, longSide: Int, properties: [CFString: Any]?) throws -> Data {
        // `kCGImageSourceThumbnailMaxPixelSize` would enlarge a small image: we cap at the original long side.
        let width = (properties?[kCGImagePropertyPixelWidth] as? Int) ?? longSide
        let height = (properties?[kCGImagePropertyPixelHeight] as? Int) ?? longSide
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(longSide, max(width, height))
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw PhotoProcessingError.unreadable
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw PhotoProcessingError.encodingFailed
        }
        // Only the quality is supplied: no property of the source is copied.
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoProcessingError.encodingFailed }
        return output as Data
    }

    /// `DateTimeOriginal` is written « 2026:08:01 07:30:00 », with no time zone: we read it in the caller's.
    private static func captureDate(in properties: [CFString: Any]?, timeZone: TimeZone) -> Date? {
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }
}
