import Foundation

/// Le journal : une entrée par jour civil, synchronisée comme les check-ins.
public protocol JournalRepository: Sendable {
    /// Les entrées des jours dont minuit tombe dans `[from, to)`, triées par jour.
    func entries(from: Date, to: Date) async throws -> [JournalEntry]
    /// Remplace l'entrée du même jour civil ; une entrée vide (`isEmpty`) supprime celle du jour.
    func save(_ entry: JournalEntry) async throws
}
