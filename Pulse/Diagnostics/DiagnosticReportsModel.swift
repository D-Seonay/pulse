import Foundation
import Observation
import PulsePersistence

/// The diagnostic reports kept on the iPhone, for the Diagnostic screen: the list, and their deletion.
@MainActor
@Observable
final class DiagnosticReportsModel {
    private(set) var reports: [DiagnosticReport] = []
    private(set) var errorMessage: String?
    /// Changes on each failure: VoiceOver announces the message once per failure.
    private(set) var failureCount = 0

    private let store: DiagnosticReportStore

    init(store: DiagnosticReportStore = AppDependencies.diagnosticReports) {
        self.store = store
    }

    func load() async {
        reports = await store.reports()
    }

    func removeAll() async {
        do {
            try await store.removeAll()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Les rapports n'ont pas pu être supprimés.")
            failureCount += 1
        }
        await load()
    }

    // MARK: - Texts

    /// « 1 plantage · 2 blocages · 1 lancement lent »; rare exceptions close the line.
    static func title(_ summary: DiagnosticReportSummary) -> String {
        var parts: [String] = []
        let crashes = summary.crashes, hangs = summary.hangs, launches = summary.slowLaunches, others = summary.otherExceptions
        if crashes > 0 { parts.append(crashes == 1 ? String(localized: "1 plantage") : String(localized: "\(crashes) plantages")) }
        if hangs > 0 { parts.append(hangs == 1 ? String(localized: "1 blocage") : String(localized: "\(hangs) blocages")) }
        if launches > 0 {
            parts.append(launches == 1 ? String(localized: "1 lancement lent") : String(localized: "\(launches) lancements lents"))
        }
        if others > 0 { parts.append(others == 1 ? String(localized: "1 autre alerte") : String(localized: "\(others) autres alertes")) }
        return parts.joined(separator: " · ")
    }

    /// The version, then the longest hang or launch and the crash reason, when the report gives them.
    static func details(_ summary: DiagnosticReportSummary) -> [String] {
        var lines: [String] = []
        if let version = summary.appVersion { lines.append(String(localized: "Pulse \(version)")) }
        if let os = summary.osVersion { lines.append(os) }
        if let reason = summary.crashReason { lines.append(String(localized: "Plantage : \(reason)")) }
        if let hang = summary.longestHangSeconds { lines.append(String(localized: "Plus long blocage : \(seconds(hang))")) }
        if let launch = summary.longestLaunchSeconds { lines.append(String(localized: "Plus long lancement : \(seconds(launch))")) }
        return lines
    }

    private static func seconds(_ value: Double) -> String {
        Duration.seconds(value).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated,
                                                 fractionalPart: .show(length: 1)))
    }
}
