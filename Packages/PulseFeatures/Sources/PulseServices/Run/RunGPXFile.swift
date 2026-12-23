import Foundation
import PulseDomain

/// Writes a run's GPX to a temporary file, ready for the share sheet. The folder only keeps the last
/// file written, stored under its session identifier: a track (location data) does not pile up there. The file is
/// removed when the detail screen is left, when the run is deleted, and with the whole folder by « Tout supprimer ».
public enum RunGPXFile {
    /// The folder of the files to share, inside the app's temporary folder.
    public static var directory: URL {
        FileManager.default.temporaryDirectory.appending(path: "PulseGPX", directoryHint: .isDirectory)
    }

    /// « Pulse-course-2026-11-25-0730.gpx », at the local time of the start.
    public static func fileName(startedAt: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: startedAt)
        let date = String(format: "%04d-%02d-%02d-%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
                          parts.hour ?? 0, parts.minute ?? 0)
        return "Pulse-course-\(date).gpx"
    }

    /// Writes the GPX of `track` in `directory` and returns its URL. What the folder contained is erased first. Called off
    /// the main thread: writing a long track does not freeze the screen.
    public static func write(_ track: RunTrack, session: WorkoutSession, calendar: Calendar,
                             directory: URL = RunGPXFile.directory) throws -> URL {
        removeAll(directory: directory)
        let folder = directory.appending(path: session.id.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName(startedAt: session.startedAt, calendar: calendar))
        let document = RunGPX.document(points: track.points, name: session.title, startedAt: session.startedAt)
        try Data(document.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// Removes the file of run `sessionID`, if it exists.
    public static func remove(sessionID: UUID, directory: URL = RunGPXFile.directory) {
        try? FileManager.default.removeItem(at: directory.appending(path: sessionID.uuidString, directoryHint: .isDirectory))
    }

    /// Empties the folder of the files to share.
    public static func removeAll(directory: URL = RunGPXFile.directory) {
        try? FileManager.default.removeItem(at: directory)
    }
}
