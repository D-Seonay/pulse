import Foundation

/// What Apple Health knows about the user's physical profile, to prefill Today.
public struct HealthProfileHints: Sendable, Equatable {
    public var sex: Sex?
    public var birthDate: Date?
    public var heightCm: Double?
    public var weightKg: Double?

    public init(sex: Sex? = nil, birthDate: Date? = nil, heightCm: Double? = nil, weightKg: Double? = nil) {
        self.sex = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        self.weightKg = weightKg
    }
}

/// Reads Apple Health samples. Implemented by `PulseHealth`; the engine and the features only see the protocol.
public protocol HealthSampleSource: Sendable {
    func requestAuthorization() async throws
    func profileHints() async throws -> HealthProfileHints
    /// What changed in Apple Health for a signal since `anchor`, looking only at samples after `start`.
    /// Without a usable anchor, the answer is a full read (`isFullRead`).
    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges
}
