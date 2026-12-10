import Foundation
import SwiftData

/// Lit dans l'historique persistant de SwiftData les modèles que les imports iCloud ont touchés depuis la lecture précédente
/// (#275) : un import qui n'apporte que des compléments, un score ou une entrée de journal ne fait pas refaire les records.
/// Seules les transactions de l'import CloudKit comptent ; les enregistrements de l'app ont déjà fait ce qu'il fallait. La
/// lecture part de la création de l'objet : l'historique des lancements précédents n'est jamais relu.
public actor CloudImportHistory: ModelActor {
    /// L'auteur des transactions écrites par l'import de `NSPersistentCloudKitContainer`.
    static let importAuthor = "NSCloudKitMirroringDelegate.import"

    public nonisolated let modelExecutor: any ModelExecutor
    public nonisolated let modelContainer: ModelContainer
    /// Le début de la prochaine lecture : la date de la dernière transaction lue.
    private var since: Date
    /// Les transactions déjà lues à la date `since`, qu'une lecture à partir de cette date retrouve.
    private var readAtSince: Set<String> = []

    public init(modelContainer: ModelContainer, since: Date = Date()) {
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.modelContainer = modelContainer
        self.since = since
    }

    /// Les noms des modèles insérés, modifiés ou supprimés par les imports iCloud depuis la lecture précédente.
    public func importedEntityNames() throws -> Set<String> {
        let since = since
        let transactions = try modelContext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>(
            predicate: #Predicate { $0.timestamp >= since }))
            .filter { !readAtSince.contains(Self.key(of: $0)) }
        if let last = transactions.map(\.timestamp).max() {
            if last > self.since { readAtSince = [] }
            self.since = last
            readAtSince.formUnion(transactions.filter { $0.timestamp == last }.map(Self.key(of:)))
        }
        let imports = transactions.filter { $0.author == Self.importAuthor }
        return Set(imports.flatMap(\.changes).map(\.changedPersistentIdentifier.entityName))
    }

    private static func key(of transaction: DefaultHistoryTransaction) -> String {
        "\(transaction.storeIdentifier)#\(transaction.transactionIdentifier)"
    }
}
