import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Test images built in memory: no photo is added to the repository. Shared by the photo test targets (services, live
/// session, run, history, planning, photos) from the `PulseTestSupport` target.
public enum TestImages {
    /// A plain JPEG of `width` × `height` pixels.
    public static func jpeg(width: Int = 64, height: Int = 48) -> Data {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return Data() }
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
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
