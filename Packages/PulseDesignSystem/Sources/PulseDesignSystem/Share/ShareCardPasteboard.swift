import Foundation
import UniformTypeIdentifiers

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The pasteboard for the image without a background: it is copied, then pasted into Instagram's story editor, where it
/// becomes a sticker placed on the user's own photo. Sharing the same image would send it as the story background.
@MainActor
public enum ShareCardPasteboard {
    public static func copy(png: Data) {
        #if os(iOS)
        UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        #endif
    }
}
