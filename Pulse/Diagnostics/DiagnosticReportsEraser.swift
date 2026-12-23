import PulseDomain
import PulsePersistence

/// « Tout supprimer » also erases the diagnostic reports kept on the iPhone, once the rest is erased. A report that cannot be
/// erased does not make the deletion fail: it contains no user data.
struct DiagnosticReportsEraser: DataEraser {
    let inner: any DataEraser
    let reports: DiagnosticReportStore

    func eraseEverything(options: EraseOptions) async throws {
        try await inner.eraseEverything(options: options)
        do {
            try await reports.removeAll()
        } catch {
            logger.failure("Rapports de diagnostic non effacés", error)
        }
    }
}
