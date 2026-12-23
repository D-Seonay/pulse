import Foundation
import Synchronization

/// Pulse sounds (#186), stored at the root of the app package (folder `Pulse/Sounds`, recreated by
/// `scripts/generate-rest-sounds.py`): the rest-end notification only plays a sound from there, and the live session screen plays it.
public enum PulseSound: String, Sendable, CaseIterable {
    /// Two rising notes, a little over a second: the end of the rest, in the app and in its notification.
    case restEnd = "pulse-rest-end.caf"
    /// A short tick for each of the last three seconds of the rest (« Bips 3-2-1 »).
    case restTick = "pulse-rest-tick.caf"
    /// Three clear rising notes, under a second: a validated set that beats a record (« Son des records »).
    case record = "pulse-record.caf"

    public var fileName: String { rawValue }
}

/// The live session sound settings (rest end, 3-2-1 beeps, records), kept per device (like the run voice announcements):
/// the sound only matters to the iPhone that rings. They only affect the sound played in the app; the notification sound is
/// set in the iOS settings.
public protocol RestSoundPreferencesStore: Sendable {
    /// « Son de fin de repos »: true by default.
    var restEndSound: Bool { get }
    /// « Bips 3-2-1 »: false by default.
    var countdownBeeps: Bool { get }
    /// « Son des records »: true by default.
    var recordSound: Bool { get }
    func setRestEndSound(_ on: Bool)
    func setCountdownBeeps(_ on: Bool)
    func setRecordSound(_ on: Bool)
}

/// Settings kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsRestSoundPreferencesStore: RestSoundPreferencesStore {
    static let restEndSoundKey = "pulse.rest.endSound"
    static let countdownBeepsKey = "pulse.rest.countdownBeeps"
    static let recordSoundKey = "pulse.session.recordSound"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var restEndSound: Bool {
        defaults.object(forKey: Self.restEndSoundKey) as? Bool ?? true
    }

    public var countdownBeeps: Bool {
        defaults.object(forKey: Self.countdownBeepsKey) as? Bool ?? false
    }

    public var recordSound: Bool {
        defaults.object(forKey: Self.recordSoundKey) as? Bool ?? true
    }

    public func setRestEndSound(_ on: Bool) {
        defaults.set(on, forKey: Self.restEndSoundKey)
    }

    public func setCountdownBeeps(_ on: Bool) {
        defaults.set(on, forKey: Self.countdownBeepsKey)
    }

    public func setRecordSound(_ on: Bool) {
        defaults.set(on, forKey: Self.recordSoundKey)
    }
}

/// In-memory settings, for tests and previews.
public final class InMemoryRestSoundPreferencesStore: RestSoundPreferencesStore {
    private struct Values {
        var restEndSound: Bool
        var countdownBeeps: Bool
        var recordSound: Bool
    }

    private let values: Mutex<Values>

    public init(restEndSound: Bool = true, countdownBeeps: Bool = false, recordSound: Bool = true) {
        values = Mutex(Values(restEndSound: restEndSound, countdownBeeps: countdownBeeps, recordSound: recordSound))
    }

    public var restEndSound: Bool {
        values.withLock { $0.restEndSound }
    }

    public var countdownBeeps: Bool {
        values.withLock { $0.countdownBeeps }
    }

    public var recordSound: Bool {
        values.withLock { $0.recordSound }
    }

    public func setRestEndSound(_ on: Bool) {
        values.withLock { $0.restEndSound = on }
    }

    public func setCountdownBeeps(_ on: Bool) {
        values.withLock { $0.countdownBeeps = on }
    }

    public func setRecordSound(_ on: Bool) {
        values.withLock { $0.recordSound = on }
    }
}
