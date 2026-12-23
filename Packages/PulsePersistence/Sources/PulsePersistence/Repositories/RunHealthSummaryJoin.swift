import Foundation
import PulseDomain
import SwiftData

/// The average heart rate and estimated RPE of Pulse runs: written to the local summary, put back on read (M8 boundary).
enum RunHealthSummaryJoin {
    /// Only runs recorded by Pulse go through the summary.
    static func isPulseRun(_ session: WorkoutSession) -> Bool {
        session.source == .pulse && session.kind == .run
    }

    /// Joins the local summary back onto each Pulse run; a run without a summary (recorded on another device) stays without heart
    /// rate or estimated RPE, other sessions stay as they are.
    static func fill(_ sessions: [WorkoutSession], in context: ModelContext) throws -> [WorkoutSession] {
        let ids = sessions.filter(isPulseRun).map(\.id)
        guard !ids.isEmpty else { return sessions }
        let summaries = try context.fetch(FetchDescriptor<StoredRunHealthSummary>(predicate: #Predicate { ids.contains($0.sessionID) }))
        let byID = Dictionary(summaries.map { ($0.sessionID, $0) }, uniquingKeysWith: { first, _ in first })
        return sessions.map { session in
            guard isPulseRun(session), let summary = byID[session.id] else { return session }
            var filled = session
            filled.averageHeartRate = summary.averageHeartRate
            filled.estimatedRPE = summary.estimatedRPE
            return filled
        }
    }

    /// Writes the summary of a Pulse run (one row per session) and returns the session without its two values, ready for the
    /// synced store. Any other session loses a possible summary (change of source or type) and comes back unchanged.
    static func store(_ session: WorkoutSession, in context: ModelContext) throws -> WorkoutSession {
        let id = session.id
        let existing = try context.first(StoredRunHealthSummary.self, where: #Predicate { $0.sessionID == id })
        guard isPulseRun(session) else {
            if let existing { context.delete(existing) }
            return session
        }
        if session.averageHeartRate == nil && session.estimatedRPE == nil {
            if let existing { context.delete(existing) }   // une ligne vide ne sert à rien
        } else if let existing {
            existing.averageHeartRate = session.averageHeartRate
            existing.estimatedRPE = session.estimatedRPE
        } else {
            context.insert(StoredRunHealthSummary(sessionID: id, averageHeartRate: session.averageHeartRate,
                                                  estimatedRPE: session.estimatedRPE))
        }
        var synced = session
        synced.averageHeartRate = nil
        synced.estimatedRPE = nil
        return synced
    }

    /// Deletes the session's local summary, if it exists.
    static func remove(sessionID id: UUID, in context: ModelContext) throws {
        try context.delete(model: StoredRunHealthSummary.self, where: #Predicate { $0.sessionID == id })
    }
}
