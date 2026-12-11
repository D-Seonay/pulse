import Foundation
import SwiftData
import Synchronization

/// Où la lecture des imports iCloud retient ses jetons d'historique d'un lancement à l'autre.
public protocol ImportHistoryStateStore: Sendable {
    func load() -> Data?
    func save(_ data: Data)
}

/// Les jetons dans la suite de préférences de l'app, que la suppression totale vide : la lecture repart alors de zéro. Seul le
/// nom de la suite est retenu : `UserDefaults` n'est pas `Sendable`.
public final class UserDefaultsImportHistoryStateStore: ImportHistoryStateStore {
    static let key = "pulse.sync.importHistory"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func load() -> Data? { defaults.data(forKey: Self.key) }

    public func save(_ data: Data) { defaults.set(data, forKey: Self.key) }
}

/// Les jetons en mémoire, pour les tests et les aperçus.
public final class InMemoryImportHistoryStateStore: ImportHistoryStateStore {
    private let data = Mutex<Data?>(nil)

    public init() {}

    public func load() -> Data? { data.withLock { $0 } }

    public func save(_ data: Data) { self.data.withLock { $0 = data } }
}

/// Lit dans l'historique persistant de SwiftData les modèles que les imports iCloud ont touchés depuis la lecture précédente
/// (#275) : un import qui n'apporte que des compléments, un score ou une entrée de journal ne fait pas refaire les records.
///
/// - Seules comptent les transactions signées d'un auteur : l'app n'en pose jamais sur ses contextes, l'import CloudKit, si.
///   Le nom exact de cet auteur n'est pas documenté : tout auteur compte, et les auteurs vus sont écrits au journal (DEBUG).
/// - La lecture part, magasin par magasin, du jeton d'historique retenu (`DefaultHistoryToken`, gardé dans les préférences) :
///   un import fait app fermée ou en arrière-plan est vu à la lecture suivante, et l'heure de l'appareil n'y entre pas.
/// - Un magasin jamais lu (premier lancement de cette version, magasin recréé après une suppression totale) part de sa
///   dernière transaction ; ce qui précède est inconnu, et la lecture rend `nil`. Le magasin local, jamais synchronisé, est
///   reconnu à ses modèles et n'est plus relu.
public actor CloudImportHistory: ModelActor {
    /// Ce que la lecture retient : le jeton de chaque magasin suivi, et les magasins locaux écartés.
    struct State: Codable {
        var tokens: [String: DefaultHistoryToken] = [:]
        var localStores: Set<String> = []
    }

    /// Les modèles du magasin local.
    static let localEntities = Set(PersistenceStack.localModels.map { String(describing: $0) })

    public nonisolated let modelExecutor: any ModelExecutor
    public nonisolated let modelContainer: ModelContainer
    private let stateStore: any ImportHistoryStateStore

    public init(modelContainer: ModelContainer, state: any ImportHistoryStateStore) {
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.modelContainer = modelContainer
        stateStore = state
    }

    /// Les noms des modèles insérés, modifiés ou supprimés par les imports depuis la lecture précédente ; `nil` quand un magasin
    /// est lu pour la première fois (ce qui précède son jeton est inconnu). Les jetons ne sont retenus qu'après une lecture
    /// réussie : une erreur laisse tout à relire.
    public func importedEntityNames() throws -> Set<String>? {
        var state = loadState()
        var names = Set<String>()
        var authors = Set<String>()
        var unknown = false
        for (store, latest) in try latestTransactionPerStore() where !state.localStores.contains(store)
            && state.tokens[store] == nil {
            if Self.isLocal(latest) {
                state.localStores.insert(store)
            } else {
                state.tokens[store] = latest.token
                unknown = true
            }
        }
        for (store, token) in state.tokens {
            let transactions = try modelContext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>(
                predicate: #Predicate { $0.token > token }))
            for transaction in transactions {
                guard let author = transaction.author else { continue }
                authors.insert(author)
                names.formUnion(transaction.changes.map(\.changedPersistentIdentifier.entityName))
            }
            if let last = transactions.map(\.token).max() { state.tokens[store] = last }
        }
        try saveState(state)
        if !authors.isEmpty {
            logger.debug("Import iCloud : auteurs \(authors.sorted().joined(separator: ", "), privacy: .public)")
        }
        return unknown ? nil : names
    }

    /// La dernière transaction de chaque magasin.
    private func latestTransactionPerStore() throws -> [String: DefaultHistoryTransaction] {
        let transactions: [DefaultHistoryTransaction]
        if #available(macOS 26, iOS 26, *) {
            var descriptor = HistoryDescriptor<DefaultHistoryTransaction>(
                sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)])
            descriptor.fetchLimit = 1   // une par magasin
            transactions = try modelContext.fetchHistory(descriptor)
        } else {
            transactions = try modelContext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>())
        }
        return Dictionary(transactions.map { ($0.storeIdentifier, $0) }) { lhs, rhs in
            lhs.transactionIdentifier > rhs.transactionIdentifier ? lhs : rhs
        }
    }

    /// Vrai pour une transaction qui ne touche que des modèles du magasin local.
    private static func isLocal(_ transaction: DefaultHistoryTransaction) -> Bool {
        let names = Set(transaction.changes.map(\.changedPersistentIdentifier.entityName))
        return !names.isEmpty && names.isSubset(of: localEntities)
    }

    /// Un état illisible (format changé) repart de zéro : la prochaine lecture rend `nil`.
    private func loadState() -> State {
        guard let data = stateStore.load() else { return State() }
        return logger.attempt("Jetons de l'historique des imports illisibles") {
            try JSONDecoder().decode(State.self, from: data)
        } ?? State()
    }

    private func saveState(_ state: State) throws {
        stateStore.save(try JSONEncoder().encode(state))
    }
}
