import Foundation
import Observation
import PulseDesignSystem
import PulseDomain

/// The state of the My Data screen (spec M7 §16): what the phone stores, the iCloud state and the exports. The full
/// deletion stays in the app's confirmation screen.
@MainActor
@Observable
public final class MyDataModel {
    /// Records per table; a missing table could not be counted.
    public private(set) var counts: [StoreTable: Int] = [:]
    public private(set) var cloudStatus: CloudAccountStatus?
    /// The last successful iCloud sync and the last error; `nil` without iCloud on this device.
    public private(set) var syncStatus: CloudSyncStatus?
    /// The last successful export, ready for the share sheet.
    public private(set) var shareURL: URL?
    public private(set) var isBusy = false
    public private(set) var errorMessage: String?
    /// One more failed read or export: the same error seen again is announced again.
    public private(set) var failureCount = 0
    /// False until the first read: the counts show « Pas encore lu » rather than a zero.
    public private(set) var hasRefreshed = false

    @ObservationIgnored private let environment: ProfileEnvironment

    public init(environment: ProfileEnvironment) {
        self.environment = environment
    }

    /// Reloads the counts, the iCloud account state and the sync state. A read that fails says so and leaves the counts as they
    /// were.
    public func refresh() async {
        do {
            counts = try await environment.inspector.counts()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes données.", bundle: .module)
            failureCount += 1
        }
        cloudStatus = await environment.inspector.cloudAccountStatus()
        syncStatus = await environment.cloudSync.status()
        hasRefreshed = true
    }

    /// The sync sentence under the account one; `nil` when there is nothing to say.
    public func syncText(now: Date) -> String? {
        CloudSyncText.status(syncStatus, account: cloudStatus, now: now)
    }

    /// Everything as JSON.
    public func exportJSON() async {
        await export { try await $0.exportJSON() }
    }

    /// Everything as CSV, one file per table, zipped.
    public func exportCSV() async {
        await export { try await $0.exportCSVArchive() }
    }

    /// One export at a time: a call during an export is ignored. A failed export does not leave the old file to share.
    private func export(_ work: (any DataExporter) async throws -> URL) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        shareURL = nil
        errorMessage = nil
        do {
            shareURL = try await work(environment.exporter)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu exporter tes données.", bundle: .module)
            failureCount += 1
        }
    }

    /// A table's count: « Pas encore lu » before the first read, « — » for a table that could not be counted, never an invented
    /// zero.
    public static func countText(_ count: Int?, hasRefreshed: Bool) -> String {
        guard hasRefreshed else { return String(localized: "Pas encore lu", bundle: .module) }
        return count.map { PulseFormat.integer(Double($0), unit: nil) } ?? "\u{2014}"
    }

    /// What VoiceOver reads for the count: « indisponible » in place of the dash.
    public static func countSpoken(_ count: Int?, hasRefreshed: Bool) -> String {
        guard hasRefreshed, count == nil else { return countText(count, hasRefreshed: hasRefreshed) }
        return String(localized: "indisponible", bundle: .module)
    }

    /// The sentence that goes with the iCloud account state; « Pas encore lu » before the first read.
    public static func cloudText(_ status: CloudAccountStatus?) -> String {
        switch status {
        case .available?: String(localized: """
            Tes séances, compléments et scores se synchronisent avec ton compte iCloud. \
            Les données d'Apple Santé restent sur ce téléphone.
            """, bundle: .module)
        case .noAccount?: String(localized: "Aucun compte iCloud : tes données restent sur ce téléphone.", bundle: .module)
        case .restricted?: String(localized: "Le compte iCloud est restreint : la synchronisation est coupée.", bundle: .module)
        case .unknown?: String(localized: "État iCloud inconnu.", bundle: .module)
        case nil: String(localized: "Pas encore lu", bundle: .module)
        }
    }
}
