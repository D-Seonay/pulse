import Foundation

/// The state of a mixed day in progress, written regularly so it can be resumed after an interruption.
public struct MixedDraft: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var programID: UUID?
    public var routineDayID: UUID?
    public var title: String
    /// The circuit with the loads chosen on the start screen.
    public var circuit: MixedCircuit
    public var startedAt: Date
    public var pauses: [RunPause]
    /// Moving seconds (pauses removed) at the end of each completed step, ascending.
    public var stepEnds: [Double]
    /// The workout already written to Health by a finish whose recording failed: the resume reuses it.
    public var healthKitUUID: UUID?
    /// True if HealthKit kept the workout to write it at unlock: it is never written a second time.
    public var healthWriteDeferred: Bool
    public var updatedAt: Date

    public init(sessionID: UUID, programID: UUID? = nil, routineDayID: UUID? = nil, title: String, circuit: MixedCircuit,
                startedAt: Date, pauses: [RunPause] = [], stepEnds: [Double] = [], healthKitUUID: UUID? = nil,
                healthWriteDeferred: Bool = false, updatedAt: Date) {
        self.sessionID = sessionID
        self.programID = programID
        self.routineDayID = routineDayID
        self.title = title
        self.circuit = circuit
        self.startedAt = startedAt
        self.pauses = pauses
        self.stepEnds = stepEnds
        self.healthKitUUID = healthKitUUID
        self.healthWriteDeferred = healthWriteDeferred
        self.updatedAt = updatedAt
    }
}
