import Foundation
import Observation
import PulseContent
import PulseDomain
import PulsePersistence

/// M2 debug screen: loaded content, store state, export, sample data, full deletion.
@MainActor
@Observable
final class DataDebugModel {
    let contentVersion: String
    let exerciseCount: Int
    let templateCount: Int
    let exercisesByPattern: [(pattern: MovementPattern, exercises: [Exercise])]
    let templates: [ProgramTemplate]
    let storeModeText: String
    private(set) var cloudStatus: CloudAccountStatus?
    private(set) var counts: [StoreTable: Int] = [:]
    private(set) var lastError: String?
    private(set) var isBusy = false
    private(set) var shareURL: URL?
    private(set) var didErase = false
    /// The result of the last creation of the development CloudKit schema; the error goes to `lastError`.
    private(set) var cloudKitSchemaResult: String?

    private let dependencies: AppDependencies

    /// `showsStoreError` false: `lastError` only shows operation failures, not the failure to open the store (the deletion sheet
    /// would take it for a deletion failure).
    init(dependencies: AppDependencies, showsStoreError: Bool = true) {
        self.dependencies = dependencies
        let content = dependencies.content
        contentVersion = content.contentVersion
        exerciseCount = content.exercises.count
        templateCount = content.programTemplates.count
        exercisesByPattern = MovementPattern.allCases.map { pattern in
            (pattern, content.exercises.filter { $0.pattern == pattern })
        }
        templates = content.programTemplates
        storeModeText = Self.text(for: dependencies.storeMode)
        lastError = showsStoreError ? dependencies.storeError?.message : nil
    }

    func exerciseName(for id: String) -> String? {
        dependencies.content.exercise(id: id)?.name.localized
    }

    func refresh() async {
        await run {
            counts = try await dependencies.inspector.counts()
            cloudStatus = await dependencies.inspector.cloudAccountStatus()
        }
    }

    func seedSampleData() async {
        await run {
            try await dependencies.seeder.seed(now: .now)
            counts = try await dependencies.inspector.counts()
        }
    }

    func exportJSON() async {
        await run { shareURL = try await dependencies.exporter.exportJSON() }
    }

    func exportCSV() async {
        await run { shareURL = try await dependencies.exporter.exportCSVArchive() }
    }

    func erase(includeAppleHealth: Bool) async {
        didErase = false
        shareURL = nil
        await run {
            do {
                try await dependencies.eraser.eraseEverything(options: EraseOptions(includeAppleHealth: includeAppleHealth))
            } catch {
                // Part of it may have been erased before the failure: the counts shown must reflect that.
                if let refreshed = try? await dependencies.inspector.counts() { counts = refreshed }
                throw error
            }
            // The erase succeeded: a failed recount must not make it pass for a failure.
            didErase = true
            counts = try await dependencies.inspector.counts()
        }
    }

    #if DEBUG
    /// Creates the whole CloudKit schema of the synced data in the development environment (`CloudKitSchemaInitializer`), off
    /// the main thread.
    func initializeCloudKitSchema() async {
        cloudKitSchemaResult = nil
        await run {
            let count = try await Task.detached(priority: .userInitiated) { try CloudKitSchemaInitializer.run() }.value
            cloudKitSchemaResult = String(localized: "Schéma CloudKit créé en développement : \(count) types.")
        }
    }
    #endif

    /// Any error becomes French text in `lastError`; nothing crashes.
    private func run(_ work: () async throws -> Void) async {
        isBusy = true
        lastError = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch {
            lastError = String(localized: "L'opération a échoué : \(String(describing: error))")
        }
    }

    private static func text(for mode: StoreMode) -> String {
        switch mode {
        case .cloud: String(localized: "iCloud")
        case .localOnly: String(localized: "Local")
        case .inMemory: String(localized: "Mémoire")
        }
    }

    static func text(for status: CloudAccountStatus?) -> String {
        switch status {
        case .available?: String(localized: "Compte iCloud disponible")
        case .noAccount?: String(localized: "Aucun compte iCloud")
        case .restricted?: String(localized: "Compte iCloud restreint")
        case .unknown?: String(localized: "État iCloud inconnu")
        case nil: String(localized: "État iCloud non lu")
        }
    }
}
