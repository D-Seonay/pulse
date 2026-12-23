import Foundation
import PulseDomain

/// The session photo rules: which sessions get them, and how many slots remain.
public enum SessionPhotoRules {
    /// Apple Health sessions take no photo: their detail screen is rebuilt from Health, not kept by Pulse.
    public static func acceptsPhotos(_ session: WorkoutSession) -> Bool {
        session.source != .appleHealth
    }

    /// The free slots of a session that already has `current`; never negative.
    public static func remainingSlots(current: Int) -> Int {
        max(0, SessionPhoto.maxPerSession - current)
    }
}
