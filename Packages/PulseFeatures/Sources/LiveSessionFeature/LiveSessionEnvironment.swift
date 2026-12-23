import Foundation
import PulseDomain
import PulseServices
import SupplementsFeature
import TrainFeature

/// Everything the live session needs from outside: the service of the session in progress, the Session tab environment (library in
/// picker mode, exercise detail screen), notification permission, the recap supplements and the clock.
public struct LiveSessionEnvironment: Sendable {
    public var service: ActiveSessionService
    public var train: TrainEnvironment
    public var notifications: any NotificationAuthorizing
    /// The supplements « autour de la séance » of the recap; `nil` for a session entered after the fact, and in tests.
    public var supplements: SupplementsEnvironment?
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// The rating request at the recap of a finished session; `nil` for an after-the-fact entry, in tests and in the UI test modes.
    public var reviewPrompt: ReviewPrompt?
    /// What is said only once per device: the « notifications désactivées » notice. In memory by default (tests, previews,
    /// after-the-fact session, which asks nothing).
    public var once: any OnceLog
    /// The screen sleep, the orientation and the setting of the full-screen rest timer; iPhone by default.
    public var restScreen: RestScreenControl
    /// « Son de fin de repos » and « Bips 3-2-1 », set per device; in memory by default (tests, previews, after-the-fact session, which
    /// has no rest).
    public var soundPreferences: any RestSoundPreferencesStore

    public init(service: ActiveSessionService, train: TrainEnvironment, notifications: any NotificationAuthorizing,
                supplements: SupplementsEnvironment? = nil, calendar: Calendar, now: @escaping @Sendable () -> Date,
                reviewPrompt: ReviewPrompt? = nil, once: any OnceLog = InMemoryOnceLog(),
                restScreen: RestScreenControl = .system,
                soundPreferences: any RestSoundPreferencesStore = InMemoryRestSoundPreferencesStore()) {
        self.service = service
        self.train = train
        self.notifications = notifications
        self.supplements = supplements
        self.calendar = calendar
        self.now = now
        self.reviewPrompt = reviewPrompt
        self.once = once
        self.restScreen = restScreen
        self.soundPreferences = soundPreferences
    }
}
