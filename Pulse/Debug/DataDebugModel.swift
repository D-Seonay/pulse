import Foundation
import Observation
import PulseContent
import PulseDomain
import PulsePersistence

/// Écran de debug M2 : contenu chargé, état du magasin, export, données d'exemple, suppression totale.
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
    /// Le résultat de la dernière création du schéma CloudKit de développement ; l'erreur va dans `lastError`.
    private(set) var cloudKitSchemaResult: String?

    private let dependencies: AppDependencies

    #if DEBUG
    /// La montre simulée, branchée sur le pont de l'app.
    func simulatedWatch() -> SimulatedWatch {
        SimulatedWatch(bridge: dependencies.watch.bridge, now: dependencies.now)
    }
    #endif

    /// `showsStoreError` faux : `lastError` ne montre que les échecs des opérations, pas celui de l'ouverture du magasin (la
    /// feuille de suppression le prendrait pour un échec de la suppression).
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
        lastError = showsStoreError ? dependencies.storeError : nil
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
                // Une partie a pu être effacée avant l'échec : les comptes affichés doivent le refléter.
                if let refreshed = try? await dependencies.inspector.counts() { counts = refreshed }
                throw error
            }
            // L'effacement a réussi : un recomptage en échec ne doit pas le faire passer pour un échec.
            didErase = true
            counts = try await dependencies.inspector.counts()
        }
    }

    #if DEBUG
    /// Crée tout le schéma CloudKit des données synchronisées dans l'environnement de développement
    /// (`CloudKitSchemaInitializer`), hors du fil principal.
    func initializeCloudKitSchema() async {
        cloudKitSchemaResult = nil
        await run {
            let count = try await Task.detached(priority: .userInitiated) { try CloudKitSchemaInitializer.run() }.value
            cloudKitSchemaResult = String(localized: "Schéma CloudKit créé en développement : \(count) types.")
        }
    }
    #endif

    /// Toute erreur devient un texte français dans `lastError` ; rien ne plante.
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
