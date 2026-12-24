import Foundation
import SwiftData
import Synchronization

/// Where the reading of iCloud imports keeps its history tokens from one launch to the next.
public protocol ImportHistoryStateStore: Sendable {
    func load() -> Data?
    func save(_ data: Data)
}

/// The tokens in the app's preferences suite, which the full erase empties: the reading then starts over from zero. Only the
/// suite name is kept: `UserDefaults` is not `Sendable`.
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

/// The tokens in memory, for tests and previews.
public final class InMemoryImportHistoryStateStore: ImportHistoryStateStore {
    private let data = Mutex<Data?>(nil)

    public init() {}

    public func load() -> Data? { data.withLock { $0 } }

    public func save(_ data: Data) { self.data.withLock { $0 = data } }
}

/// Reads, in SwiftData's persistent history, the models that iCloud imports touched since the previous read
/// (#275): an import that only brings supplements, a score or a journal entry does not make the records be redone.
///
/// - Only transactions signed by an author count: the app never sets one on its contexts, the CloudKit import does.
///   The exact name of this author is not documented: any author counts, and the authors seen are written to the log (DEBUG).
/// - The read starts, store by store, from the kept history token (`DefaultHistoryToken`, kept in the preferences):
///   an import made while the app was closed or in the background is seen at the next read, and the device time plays no part.
/// - A store never read (first launch of this version, store recreated after a full erase) starts from its
///   latest transaction; what precedes it is unknown, and the read returns `nil`. The local store, never synced, is
///   recognized by its models and is no longer read.
public actor CloudImportHistory: ModelActor {
    /// What the read keeps: the token of each tracked store, and the local stores that are set aside.
    struct State: Codable {
        var tokens: [String: DefaultHistoryToken] = [:]
        var localStores: Set<String> = []
    }

    /// The models of the local store.
    static let localEntities = Set(PersistenceStack.localModels.map { String(describing: $0) })

    public nonisolated let modelExecutor: any ModelExecutor
    public nonisolated let modelContainer: ModelContainer
    private let stateStore: any ImportHistoryStateStore

    public init(modelContainer: ModelContainer, state: any ImportHistoryStateStore) {
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.modelContainer = modelContainer
        stateStore = state
    }

    /// The names of the models inserted, changed or deleted by imports since the previous read; `nil` when a store
    /// is read for the first time (what precedes its token is unknown). Tokens are kept only after a successful
    /// read: an error leaves everything to read again.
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

    /// The latest transaction of each store.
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

    /// True for a transaction that only touches models of the local store.
    private static func isLocal(_ transaction: DefaultHistoryTransaction) -> Bool {
        let names = Set(transaction.changes.map(\.changedPersistentIdentifier.entityName))
        return !names.isEmpty && names.isSubset(of: localEntities)
    }

    /// An unreadable state (format changed) starts over from zero: the next read returns `nil`.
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
