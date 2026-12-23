import Foundation
import PulseDomain

/// A diagnostic report kept on the iPhone: its JSON file, as MetricKit delivered it, and what it says.
public struct DiagnosticReport: Sendable, Equatable, Identifiable {
    /// The file name, unique.
    public var id: String { fileURL.lastPathComponent }
    /// The report JSON, shared as is by the share sheet.
    public let fileURL: URL
    /// The time the app received the report, read from the file name.
    public let receivedAt: Date
    public let summary: DiagnosticReportSummary

    public init(fileURL: URL, receivedAt: Date, summary: DiagnosticReportSummary) {
        self.fileURL = fileURL
        self.receivedAt = receivedAt
        self.summary = summary
    }
}

/// The latest MetricKit diagnostic reports (crashes, hangs, slow launches), kept in a folder on the iPhone: never in SwiftData
/// or iCloud, excluded from backup, and never sent. The user reads them in the Diagnostic screen and decides whether to share
/// them. Beyond `limit`, the oldest are deleted, those without a crash first: a crash is the most useful to support. Before
/// writing, the free texts of the report are removed (`DiagnosticReportSanitizer`).
///
/// One file per report: `pulse-diagnostic-<aaaammjj-hhmmssmmm UTC>-<8 caractères>.json`. The name carries the reception time,
/// and the order of the names is the order of reception; no file date is read.
public actor DiagnosticReportStore {
    public static let defaultLimit = 10
    static let prefix = "pulse-diagnostic-"
    static let suffix = ".json"

    private let directory: URL
    private let limit: Int
    private let now: @Sendable () -> Date

    public init(directory: URL, limit: Int = DiagnosticReportStore.defaultLimit, now: @escaping @Sendable () -> Date = { Date() }) {
        self.directory = directory
        self.limit = max(1, limit)
        self.now = now
    }

    /// Keeps a report's JSON and deletes the oldest beyond the limit. `nil` for unreadable JSON or a report with no diagnostic at
    /// all: nothing is written.
    @discardableResult
    public func save(_ json: Data) throws -> DiagnosticReport? {
        guard let cleaned = DiagnosticReportSanitizer.sanitized(json), let summary = DiagnosticReportSummary(json: cleaned),
              summary.total > 0 else { return nil }
        try prepareDirectory()
        let receivedAt = now()
        let suffix = UUID().uuidString.prefix(8).lowercased()
        let url = directory.appendingPathComponent("\(Self.prefix)\(Self.stamp(receivedAt))-\(suffix)\(Self.suffix)")
        try cleaned.write(to: url, options: .atomic)
        prune()
        return DiagnosticReport(fileURL: url, receivedAt: Self.receivedAt(of: url) ?? receivedAt, summary: summary)
    }

    /// The kept reports, from most recent to oldest. An unreadable file is skipped.
    public func reports() -> [DiagnosticReport] {
        reportFiles().prefix(limit).compactMap { url in
            // swiftlint:disable:next silent_try - un fichier illisible est passé (documenté)
            guard let data = try? Data(contentsOf: url), let summary = DiagnosticReportSummary(json: data),
                  let receivedAt = Self.receivedAt(of: url) else { return nil }
            return DiagnosticReport(fileURL: url, receivedAt: receivedAt, summary: summary)
        }
    }

    /// Deletes all the kept reports; the other files in the folder are not touched.
    public func removeAll() throws {
        for url in reportFiles() {
            try FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Files

    /// Beyond the limit, keeps the most recent reports with a crash, then the most recent of the others; an unreadable file goes
    /// first.
    private func prune() {
        let files = reportFiles()
        guard files.count > limit else { return }
        // `files` goes from most recent to oldest: a stable sort by rank keeps this order within each rank.
        let ranked = files.map { url -> (url: URL, rank: Int) in
            // swiftlint:disable:next silent_try - un fichier illisible part en premier (documenté)
            let summary = (try? Data(contentsOf: url)).flatMap(DiagnosticReportSummary.init(json:))
            return (url, summary.map { $0.crashes > 0 ? 0 : 1 } ?? 2)
        }
        let kept = Set([0, 1, 2].flatMap { rank in ranked.filter { $0.rank == rank }.map(\.url) }.prefix(limit))
        for url in files where !kept.contains(url) {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                logger.failure("Rapport de diagnostic non supprimé", error)
            }
        }
    }

    /// The report files in the folder, from most recent to oldest (reverse order of the names).
    private func reportFiles() -> [URL] {
        // swiftlint:disable:next silent_try - dossier absent tant qu'aucun rapport n'est arrivé
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { $0.hasPrefix(Self.prefix) && $0.hasSuffix(Self.suffix) }
            .sorted(by: >)
            .map { directory.appendingPathComponent($0) }
    }

    /// Creates the folder if missing and sets the backup exclusion on every write: the reports stay on this iPhone.
    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = directory
        try url.setResourceValues(values)
    }

    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "yyyyMMdd-HHmmssSSS"
        return formatter
    }

    static func stamp(_ date: Date) -> String {
        formatter().string(from: date)
    }

    /// The time read from the file name; `nil` for a name that does not follow the format.
    static func receivedAt(of url: URL) -> Date? {
        let name = url.lastPathComponent
        guard name.hasPrefix(prefix) else { return nil }
        let stamp = name.dropFirst(prefix.count).prefix("yyyyMMdd-HHmmssSSS".count)
        return formatter().date(from: String(stamp))
    }
}
