import Foundation
import SwiftData

extension ModelContext {
    /// Premier enregistrement qui satisfait le prédicat, ou nil.
    func first<T: PersistentModel>(_ type: T.Type, where predicate: Predicate<T>) throws -> T? {
        var descriptor = FetchDescriptor<T>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    /// Enregistre, ou annule les changements en attente si l'enregistrement échoue : un changement refusé ne reste pas dans le
    /// contexte, où il partirait avec l'enregistrement suivant, longtemps après que l'appelant a vu l'échec (#216). L'erreur
    /// remonte toujours : rien n'est jeté en silence. Chaque opération d'un dépôt finit par son propre enregistrement ; le
    /// contexte ne porte donc jamais le changement d'une opération déjà rendue comme réussie.
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
