import Foundation
import PulseDomain

/// Un dépôt de profil dont la prochaine lecture peut attendre : elle lit d'abord, puis reste suspendue jusqu'à `releaseGate()` et
/// rend ce qu'elle avait lu, périmé si le test a écrit entre-temps. Partagé par les cibles de test des onglets, qui vérifient
/// qu'une relecture demandée pendant une lecture a bien lieu.
public actor GatedProfileRepository: ProfileRepository {
    private let base: any ProfileRepository
    private var gateArmed = false
    private var gate: CheckedContinuation<Void, Never>?
    public private(set) var reads = 0

    public init(base: any ProfileRepository) {
        self.base = base
    }

    /// La prochaine lecture attend `releaseGate()`.
    public func armGate() { gateArmed = true }

    public var isSuspended: Bool { gate != nil }

    public func releaseGate() {
        gate?.resume()
        gate = nil
    }

    /// Attend qu'une lecture soit suspendue ; faux si aucune ne l'est après cinq secondes (une régression échoue au lieu de
    /// bloquer la suite).
    public func waitUntilSuspended() async -> Bool {
        var polls = 0
        while gate == nil {
            polls += 1
            guard polls < 5_000 else { return false }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    public func load() async throws -> UserProfile? {
        reads += 1
        let loaded = try await base.load()
        if gateArmed {
            gateArmed = false
            await withCheckedContinuation { gate = $0 }
        }
        return loaded
    }

    public func save(_ profile: UserProfile) async throws {
        try await base.save(profile)
    }

    public func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }

    @discardableResult
    public func update(_ transform: @Sendable (inout UserProfile) throws -> Void) async throws -> ProfileUpdate? {
        try await base.update(transform)
    }
}
