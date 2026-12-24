import Foundation

/// What a MetricKit diagnostic report says, read from its JSON (`MXDiagnosticPayload.jsonRepresentation()`): how many crashes,
/// hangs and slow launches, the app and iOS versions, and the end of the covered period. The report only carries call stacks
/// and device metadata; no Health data enters it.
public struct DiagnosticReportSummary: Sendable, Equatable {
    public var crashes: Int
    public var hangs: Int
    public var slowLaunches: Int
    /// CPU and disk write exceptions: rare, kept without detail.
    public var otherExceptions: Int
    /// « 1.0.4 (7) », read from the first diagnostic that gives it.
    public var appVersion: String?
    /// « iPhone OS 26.1 (23B85) », as MetricKit writes it.
    public var osVersion: String?
    /// The end of the period covered by the report; `nil` when the date cannot be read.
    public var periodEnd: Date?
    /// The reason of the first crash (« Namespace SIGNAL, Code 0xb »), otherwise its signal.
    public var crashReason: String?
    /// The longest hang in the report, in seconds.
    public var longestHangSeconds: Double?
    /// The longest slow launch in the report, in seconds.
    public var longestLaunchSeconds: Double?

    public init(crashes: Int = 0, hangs: Int = 0, slowLaunches: Int = 0, otherExceptions: Int = 0, appVersion: String? = nil,
                osVersion: String? = nil, periodEnd: Date? = nil, crashReason: String? = nil, longestHangSeconds: Double? = nil,
                longestLaunchSeconds: Double? = nil) {
        self.crashes = crashes
        self.hangs = hangs
        self.slowLaunches = slowLaunches
        self.otherExceptions = otherExceptions
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.periodEnd = periodEnd
        self.crashReason = crashReason
        self.longestHangSeconds = longestHangSeconds
        self.longestLaunchSeconds = longestLaunchSeconds
    }

    /// The number of diagnostics in the report, all kinds together; zero for an empty report.
    public var total: Int { crashes + hangs + slowLaunches + otherExceptions }

    /// `nil` when the bytes are not a JSON object. A missing key or one of an unexpected type counts for nothing: the MetricKit
    /// format can gain fields from one iOS version to the next.
    public init?(json: Data) {
        // swiftlint:disable:next silent_try - un rapport illisible rend nil, contrat de init(json:)
        guard let root = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return nil }
        let crashes = Self.diagnostics(root["crashDiagnostics"])
        let hangs = Self.diagnostics(root["hangDiagnostics"])
        let launches = Self.diagnostics(root["appLaunchDiagnostics"])
        let others = Self.diagnostics(root["cpuExceptionDiagnostics"]) + Self.diagnostics(root["diskWriteExceptionDiagnostics"])
        let all = crashes + hangs + launches + others
        self.init(crashes: crashes.count, hangs: hangs.count, slowLaunches: launches.count, otherExceptions: others.count)
        appVersion = all.lazy.compactMap(Self.appVersion).first
        osVersion = all.lazy.compactMap { $0["osVersion"] as? String }.first
        periodEnd = (root["timeStampEnd"] as? String).flatMap(Self.date)
        crashReason = crashes.first.flatMap(Self.crashReason)
        longestHangSeconds = hangs.compactMap { ($0["hangDuration"] as? String).flatMap(Self.seconds) }.max()
        longestLaunchSeconds = launches.compactMap { ($0["launchDuration"] as? String).flatMap(Self.seconds) }.max()
    }

    // MARK: - Reading

    /// The metadata (`diagnosticMetaData`) of each diagnostic in a list.
    private static func diagnostics(_ value: Any?) -> [[String: Any]] {
        guard let list = value as? [[String: Any]] else { return [] }
        return list.map { $0["diagnosticMetaData"] as? [String: Any] ?? [:] }
    }

    private static func appVersion(_ metadata: [String: Any]) -> String? {
        guard let version = metadata["appVersion"] as? String else { return nil }
        guard let build = metadata["appBuildVersion"] as? String, !build.isEmpty else { return version }
        return "\(version) (\(build))"
    }

    private static func crashReason(_ metadata: [String: Any]) -> String? {
        if let reason = metadata["terminationReason"] as? String, !reason.isEmpty { return reason }
        if let signal = metadata["signal"] as? Int { return "Signal \(signal)" }
        return nil
    }

    /// « 3.5 sec », « 8000 ms », « 1.2 min »: the duration in seconds; `nil` for an unknown unit.
    static func seconds(_ text: String) -> Double? {
        let parts = text.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count == 2, let value = Double(parts[0]) else { return nil }
        switch parts[1].lowercased() {
        case "ms": return value / 1000
        case "s", "sec", "secs", "second", "seconds": return value
        case "min", "mins", "minute", "minutes": return value * 60
        default: return nil
        }
    }

    /// MetricKit writes « 2026-11-24 09:30:00 », in the iPhone time zone; an ISO 8601 date is also read.
    static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let date = formatter.date(from: text) { return date }
        // swiftlint:disable:next silent_try - date facultative du rapport, nil attendu
        return try? Date(text, strategy: .iso8601)
    }
}
