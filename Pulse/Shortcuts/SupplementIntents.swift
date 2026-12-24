import AppIntents
import Foundation
import PulseDomain
import PulseServices

/// A Pulse supplement, for Siri and the Shortcuts app: its name is enough to designate it.
struct SupplementEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Complément"
    static let defaultQuery = SupplementEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }

    init(_ supplement: Supplement) {
        self.init(id: supplement.id, name: supplement.name)
    }
}

/// The supplements offered and searched: not archived, those still to take today first (`SupplementShortcut`).
struct SupplementEntityQuery: EntityStringQuery {
    @Dependency private var dependencies: AppDependencies

    /// Archived ones included: a shortcut saved before archiving still resolves, and the intent says the supplement is no longer
    /// in Pulse rather than failing.
    func entities(for identifiers: [UUID]) async throws -> [SupplementEntity] {
        try dependencies.requireStorage()
        let overview = try await dependencies.supplementService.overview()
        return SupplementShortcut.entities(for: identifiers, in: overview).map(SupplementEntity.init)
    }

    func suggestedEntities() async throws -> [SupplementEntity] {
        try await supplements().map(SupplementEntity.init)
    }

    func entities(matching string: String) async throws -> [SupplementEntity] {
        SupplementShortcut.matching(string, in: try await supplements()).map(SupplementEntity.init)
    }

    private func supplements() async throws -> [Supplement] {
        try dependencies.requireStorage()
        return SupplementShortcut.suggestions(try await dependencies.supplementService.overview())
    }
}

/// « J'ai pris ma créatine »: checks the supplement for today, like the « Pris » action of a reminder, without opening the app.
/// Stock, Apple Health and reminders follow through the supplement service. Asks for unlocking: nothing is checked from a
/// locked iPhone.
struct TakeSupplementIntent: AppIntent {
    static let title: LocalizedStringResource = "Cocher un complément"
    static let description = IntentDescription("Coche la prise du jour d'un complément dans Pulse.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Complément", requestValueDialog: IntentDialog("Quel complément as-tu pris ?"))
    var supplement: SupplementEntity

    @Dependency private var dependencies: AppDependencies
    @Dependency private var router: AppRouter

    func perform() async throws -> some IntentResult & ProvidesDialog {
        // With no open store, the supplement would be unknown to the fallback store: the intake is refused, and said (#216).
        if let refusal = dependencies.storageRefusal { return .result(dialog: IntentDialog("\(refusal)")) }
        let service = dependencies.supplementService
        // A supplement archived since the shortcut was saved is not checked: the service would accept the intake.
        if let refusal = SupplementShortcut.refusal(supplementID: supplement.id, in: try await service.overview()) {
            return .result(dialog: IntentDialog("\(ShortcutText.supplement(refusal, name: supplement.name))"))
        }
        let recorded = try await service.take(supplementID: supplement.id)
        let known = recorded ? [] : try await service.overview().supplements
        let outcome = SupplementShortcut.outcome(recorded: recorded, supplementID: supplement.id, known: known)
        if recorded { await router.supplementsChanged() }
        return .result(dialog: IntentDialog("\(ShortcutText.supplement(outcome, name: supplement.name))"))
    }
}
