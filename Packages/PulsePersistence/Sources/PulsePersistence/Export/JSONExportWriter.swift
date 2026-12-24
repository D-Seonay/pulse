import Foundation
import PulseDomain

/// Export header: versions, date, language.
public struct ExportMetadata: Sendable {
    public var appVersion: String
    public var contentVersion: String
    public var locale: String
    public var exportedAt: Date

    public init(appVersion: String, contentVersion: String, locale: String, exportedAt: Date) {
        self.appVersion = appVersion
        self.contentVersion = contentVersion
        self.locale = locale
        self.exportedAt = exportedAt
    }
}

/// Builds and writes the export JSON document (spec M2 §6.1).
public enum JSONExportWriter {
    public static func document(from snapshot: ExportSnapshot, metadata: ExportMetadata,
                                exerciseNames: (String) -> String?) -> ExportDocument {
        var names: [String: String] = [:]
        for id in snapshot.referencedContentExerciseIDs {
            if let name = exerciseNames(id) { names[id] = name }
        }
        return ExportDocument(schemaVersion: Int(PulseMigrationPlan.currentSchema.versionIdentifier.major),
                              contentVersion: metadata.contentVersion,
                              appVersion: metadata.appVersion, exportedAt: metadata.exportedAt, locale: metadata.locale,
                              profile: snapshot.profile,
                              programs: snapshot.programs, userExercises: snapshot.userExercises,
                              exerciseSettings: snapshot.exerciseSettings,
                              workoutSessions: snapshot.workoutSessions, runTracks: snapshot.runTracks,
                              sessionPhotos: snapshot.sessionPhotos,
                              scheduledDays: snapshot.scheduledDays,
                              dailyRecoveries: snapshot.dailyRecoveries, checkIns: snapshot.checkIns,
                              journalEntries: snapshot.journalEntries, painEpisodes: snapshot.painEpisodes,
                              supplements: snapshot.supplements, supplementIntakes: snapshot.supplementIntakes,
                              bodyMeasurements: snapshot.bodyMeasurements, personalRecords: snapshot.personalRecords,
                              contentExercises: names)
    }

    /// Writes `Pulse-AAAA-MM-JJ.json` in `directory` and returns its URL.
    public static func write(_ document: ExportDocument, to directory: URL, date: Date, timeZone: TimeZone) throws -> URL {
        let url = directory.appendingPathComponent("Pulse-\(ExportNaming.dayStamp(date, timeZone: timeZone)).json")
        try ExportCoding.encoder(timeZone: timeZone).encode(document).write(to: url, options: .atomic)
        return url
    }
}

enum ExportNaming {
    /// The free path of a photo: `photoPath`, then with 4 characters of its identifier (8, 12… on a new collision).
    static func uniquePhotoPath(_ photo: SessionPhoto, timeZone: TimeZone, taken: Set<String>) -> String {
        let base = photoPath(photo, timeZone: timeZone)
        guard taken.contains(base) else { return base }
        let id = photo.id.uuidString.lowercased().replacingOccurrences(of: "-", with: "")
        let stem = base.dropLast(".jpg".count)
        var length = 4
        while length < id.count {
            let candidate = "\(stem)-\(id.prefix(length)).jpg"
            if !taken.contains(candidate) { return candidate }
            length += 4
        }
        return "\(stem)-\(id).jpg"
    }

    /// `photos/AAAA-MM-JJ-<8 premiers caractères de la séance>-<rang + 1>.jpg`, the day being the one the photo was taken.
    static func photoPath(_ photo: SessionPhoto, timeZone: TimeZone) -> String {
        let session = photo.sessionID.uuidString.prefix(8).lowercased()
        return "photos/\(dayStamp(photo.createdAt, timeZone: timeZone))-\(session)-\(photo.order + 1).jpg"
    }

    /// `AAAA-MM-JJ` in the given time zone.
    static func dayStamp(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
