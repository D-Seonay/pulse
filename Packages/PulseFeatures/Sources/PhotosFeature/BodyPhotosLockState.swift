import Foundation
import PulseServices

/// The body photos lock. `unavailable`: the iPhone has no passcode, so there is neither lock nor encryption.
public enum BodyPhotosLockState: Equatable, Sendable {
    case locked
    case unlocked
    case unavailable
}

/// A photo ready to save: the image already straightened, downsized and cleaned, and the proposed date.
public struct BodyPhotoDraft: Equatable, Sendable {
    public var processed: ProcessedPhoto
    /// The capture date from the metadata, otherwise now; never in the future.
    public var takenAt: Date
}
