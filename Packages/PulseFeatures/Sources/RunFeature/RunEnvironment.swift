import Foundation
import PulseDomain
import PulseServices

/// Everything the run needs from outside: the run service, the tracks, the settings, the strength session state (one session
/// at a time), the clock and the calendar.
public struct RunEnvironment {
    public var service: RunSessionService
    public var tracks: any RunTrackRepository
    public var preferences: any RunPreferencesStore
    /// True if a strength session is in progress: the run does not start on top of it.
    public var isStrengthSessionActive: @MainActor () -> Bool
    public var now: @Sendable () -> Date
    public var calendar: Calendar
    /// The session photos, for the recap's Photos section; `nil`: no section (previews, tests).
    public var sessionPhotos: SessionPhotoService?

    public init(service: RunSessionService, tracks: any RunTrackRepository, preferences: any RunPreferencesStore,
                isStrengthSessionActive: @escaping @MainActor () -> Bool, now: @escaping @Sendable () -> Date,
                calendar: Calendar, sessionPhotos: SessionPhotoService? = nil) {
        self.service = service
        self.tracks = tracks
        self.preferences = preferences
        self.isStrengthSessionActive = isStrengthSessionActive
        self.now = now
        self.calendar = calendar
        self.sessionPhotos = sessionPhotos
    }
}
