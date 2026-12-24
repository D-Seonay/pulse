import Foundation
import SwiftData

/// The average heart rate and estimated RPE of a Pulse run, kept in the local store: the session's synced row
/// carries them as `nil` (M8 boundary). One row per session: `sessionID` is a unique key (the local store is not
/// subject to the CloudKit rules).
@Model
public final class StoredRunHealthSummary {
    @Attribute(.unique) public var sessionID: UUID = UUID()
    public var averageHeartRate: Double?
    public var estimatedRPE: Double?

    public init(sessionID: UUID, averageHeartRate: Double?, estimatedRPE: Double?) {
        self.sessionID = sessionID
        self.averageHeartRate = averageHeartRate
        self.estimatedRPE = estimatedRPE
    }
}
