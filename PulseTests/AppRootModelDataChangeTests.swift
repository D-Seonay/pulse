import Foundation
@testable import Pulse
import PulseDomain
import PulseServices
import Testing
import TrainFeature

/// Ce que la racine fait quand un écran change des données que d'autres onglets affichent (#207), et l'apparence montrée avant
/// que le profil ne soit lu (#208).
@MainActor
@Suite struct AppRootModelDataChangeTests {
    private static let day = Date(timeIntervalSince1970: 1_793_000_000)

    private static func profile(appearance: Appearance = .system) -> UserProfile {
        var profile = UserProfile(firstName: "Mathéo", onboardingCompletedAt: day, createdAt: day)
        profile.appearance = appearance
        return profile
    }

    /// Une séance supprimée dans l'historique d'un onglet : l'environnement de l'onglet prévient la racine, qui relit les onglets.
    @Test func aChangeInOneTabReloadsTheTabs() async throws {
        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile())
        let model = AppRootModel(dependencies: dependencies, changes: NotificationCenter())
        await model.load()
        let train = try #require(model.train)
        let session = WorkoutSession(startedAt: Self.day, endedAt: Self.day.addingTimeInterval(3_600), kind: .strength,
                                     source: .pulse, status: .completed, title: "Séance", createdAt: Self.day, updatedAt: Self.day)
        try await dependencies.workouts.save(session)
        #expect(model.dataChangeReloads == 0)

        try await train.sessionDetailModel(sessionID: session.id).delete()
        await model.pendingDataChangeReload?.value
        #expect(model.dataChangeReloads == 1)
    }

    /// Three changes in a row are read by a single reload: it has not started reading when the last one arrives. A change
    /// that arrives during a reload is worth one more, which `CoalescedReloadTests` covers with a reload it holds.
    @Test func changesInARowAreReadByOneReload() async throws {
        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile())
        let model = AppRootModel(dependencies: dependencies, changes: NotificationCenter())
        await model.load()

        model.tabsDataChanged()
        model.tabsDataChanged()
        model.tabsDataChanged()
        await model.pendingDataChangeReload?.value
        #expect(model.dataChangeReloads == 1)
    }

    /// La relecture faite après un changement vaut celle d'un retour au premier plan : l'enregistrement qui l'a causée ne fait
    /// pas tout relire une seconde fois au retour suivant.
    @Test func aDataChangeReloadIsNotRedoneByTheNextActivation() async throws {
        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile())
        let model = AppRootModel(dependencies: dependencies, changes: NotificationCenter())
        await model.load()
        model.noteDataChange(.save)
        model.tabsDataChanged()
        await model.pendingDataChangeReload?.value
        #expect(model.dataChangeReloads == 1)

        await model.becameActive(at: dependencies.now().addingTimeInterval(30))
        #expect(model.activationReloads == 0)
    }

    /// Un changement de fuseau, ou un import iCloud sans séance, fait relire les onglets mais pas refaire les records (#275).
    @Test func anExternalChangeWithoutSessionsDoesNotRecomputeTheRecords() async throws {
        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile())
        let model = AppRootModel(dependencies: dependencies, changes: NotificationCenter())
        await model.load()
        // Le recalcul de la version, s'il restait à faire.
        _ = await model.recordsRepairTask?.value
        model.noteDataChange(.external(affectsRecords: false))
        await model.becameActive(at: dependencies.now().addingTimeInterval(30))
        #expect(model.activationReloads == 1)
        #expect(await model.recordsRepairTask?.value == false)
    }

    @Test func noReloadOutsideTheTabs() async {
        let model = AppRootModel(dependencies: .testing())
        await model.load()
        model.tabsDataChanged()
        #expect(model.pendingDataChangeReload == nil && model.dataChangeReloads == 0)
    }

    /// Le temps de lire le profil, l'apparence retenue au dernier lancement ; ensuite celle du profil, ou Clair sans profil.
    @Test func launchAppearanceShowsOnlyWhileLoading() async throws {
        let onboarding = AppRootModel(dependencies: .testing(), launchAppearance: .dark)
        #expect(onboarding.appearance == .dark)
        await onboarding.load()
        #expect(onboarding.destination == .onboarding && onboarding.appearance == .light)

        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile(appearance: .system))
        let main = AppRootModel(dependencies: dependencies, launchAppearance: .dark)
        await main.load()
        #expect(main.appearance == .system)
    }

    @Test func testStoresNeverReadTheSharedAppearance() {
        #expect(AppDependencies.testing().launchAppearance == .light)
    }
}
