import Foundation

/// What starts a run: the title and, for a planned session, its goal and its origin.
public struct RunLaunch: Sendable, Equatable, Codable {
    public var title: String
    public var programID: UUID?
    public var routineDayID: UUID?
    public var runType: RunType?
    public var targetMinutes: Int?
    public var targetKm: Double?
    /// Engine adjustment to recall during the run, in French.
    public var adjustmentNote: String?
    /// The intervals to guide, block by block, after the engine adjustment; `nil` for a free run. Absent from older drafts.
    public var intervals: IntervalWorkout?
    /// The target pace taken from recent best efforts (easy or long run, or interval efforts); `nil` without a usable effort or for
    /// a free run. Absent from older drafts.
    public var paceTarget: RunPaceTarget?

    public init(title: String, programID: UUID? = nil, routineDayID: UUID? = nil, runType: RunType? = nil,
                targetMinutes: Int? = nil, targetKm: Double? = nil, adjustmentNote: String? = nil, intervals: IntervalWorkout? = nil,
                paceTarget: RunPaceTarget? = nil) {
        self.title = title
        self.programID = programID
        self.routineDayID = routineDayID
        self.runType = runType
        self.targetMinutes = targetMinutes
        self.targetKm = targetKm
        self.adjustmentNote = adjustmentNote
        self.intervals = intervals
        self.paceTarget = paceTarget
    }

    /// Progress 0…1 toward the goal; `nil` without a goal, or without distance when the goal is a distance.
    /// Not capped above 1, so the « objectif atteint » announcement fires at 1 or more.
    public func targetProgress(movingSeconds: Double, distanceMeters: Double?) -> Double? {
        if let targetMinutes, targetMinutes > 0 {
            return movingSeconds / (Double(targetMinutes) * 60)
        }
        if let targetKm, targetKm > 0, let distanceMeters {
            return distanceMeters / (targetKm * 1_000)
        }
        return nil
    }
}
