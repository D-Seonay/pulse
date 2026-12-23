import Foundation
import MetricKit
import PulseDomain
import PulsePersistence
import UIKit

extension AppDependencies {
    /// The only repository of diagnostic reports: the collector writes there, the Diagnostic screen reads it. In Application Support,
    /// excluded from backup by the repository; never in SwiftData or iCloud.
    static let diagnosticReports = DiagnosticReportStore(
        directory: URL.applicationSupportDirectory.appending(path: "Pulse/Diagnostics", directoryHint: .isDirectory))
}

/// Receives MetricKit diagnostic reports (crashes, hangs, slow launches, delivered at the next launch) and keeps them on the
/// iPhone. Nothing is sent: the user sees them on the Diagnostic screen and chooses to share them. Daily metrics reports
/// (`MXMetricPayload`) are not requested.
final class MetricKitReportCollector: NSObject, MXMetricManagerSubscriber, Sendable {
    private let store: DiagnosticReportStore

    init(store: DiagnosticReportStore = AppDependencies.diagnosticReports) {
        self.store = store
    }

    /// At launch: MetricKit then delivers the pending reports.
    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let reports = payloads.map { $0.jsonRepresentation() }
        let store = store
        Task { @MainActor in
            // Delivered just after launch, the app may go back to the background before the write ends: iOS gives it time to finish.
            let background = BackgroundTask(name: "Rapports MetricKit")
            for json in reports {
                // A report that fails to be written (disk full) is lost: it is only a diagnostic.
                do {
                    _ = try await store.save(json)
                } catch {
                    logger.failure("Rapport MetricKit non enregistré", error)
                }
            }
            background.end()
        }
    }
}

/// A UIKit background task, ended only once: when the work ends, or when iOS takes back the time it granted.
@MainActor
private final class BackgroundTask {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
