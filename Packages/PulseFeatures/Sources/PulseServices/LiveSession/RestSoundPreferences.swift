import Foundation
import Synchronization

/// Les sons de Pulse (#186), rangés à la racine du paquet de l'app (dossier `Pulse/Sounds`, recréé par
/// `scripts/generate-rest-sounds.py`) : la notification de fin de repos ne lit un son que là, et l'écran de séance joue le même.
public enum PulseSound: String, Sendable, CaseIterable {
    /// Deux notes montantes, un peu plus d'une seconde : la fin du repos, dans l'app et dans sa notification.
    case restEnd = "pulse-rest-end.caf"
    /// Un tic bref, pour chacune des trois dernières secondes du repos (« Bips 3-2-1 »).
    case restTick = "pulse-rest-tick.caf"
    /// Trois notes claires qui montent, sous la seconde : une série validée qui bat un record (« Son des records »).
    case record = "pulse-record.caf"

    public var fileName: String { rawValue }
}

/// Les réglages des sons de la séance (fin de repos, bips 3-2-1, records), gardés par appareil (comme les annonces vocales de
/// la course) : le son ne concerne que l'iPhone qui sonne. Ils ne touchent qu'au son joué dans l'app ; celui de la notification
/// se règle dans les réglages d'iOS.
public protocol RestSoundPreferencesStore: Sendable {
    /// « Son de fin de repos » : vrai par défaut.
    var restEndSound: Bool { get }
    /// « Bips 3-2-1 » : faux par défaut.
    var countdownBeeps: Bool { get }
    /// « Son des records » : vrai par défaut.
    var recordSound: Bool { get }
    func setRestEndSound(_ on: Bool)
    func setCountdownBeeps(_ on: Bool)
    func setRecordSound(_ on: Bool)
}

/// Réglages gardés dans `UserDefaults`. Seul le nom de la suite est retenu : `UserDefaults` n'est pas `Sendable`.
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

/// Réglages en mémoire, pour les tests et les aperçus.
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
