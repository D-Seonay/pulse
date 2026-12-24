import Foundation
@testable import Pulse
import PulseDomain
import PulseServices
import Testing
import TrainFeature

/// What the root does when a screen changes data that other tabs display (#207), and the appearance shown before the
/// profile is read (#208).
@MainActor
@Suite struct AppRootModelDataChangeTests {
    private static let day = Date(timeIntervalSince1970: 1_793_000_000)

    private static func profile(appearance: Appearance = .system) -> UserProfile {
        var profile = UserProfile(firstName: "Mathéo", onboardingCompletedAt: day, createdAt: day)
        profile.appearance = appearance
        return profile
    }

    /// A session deleted in a tab's history: the tab's environment notifies the root, which reloads the tabs.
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

    /// The reload done after a change counts as the one of a return to the foreground: the save that caused it does not make
    /// everything reload a second time on the next return.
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

    /// A time zone change, or an iCloud import without sessions, reloads the tabs but does not recompute the records (#275).
    @Test func anExternalChangeWithoutSessionsDoesNotRecomputeTheRecords() async throws {
        let dependencies = AppDependencies.testing()
        try await dependencies.profiles.save(Self.profile())
        let model = AppRootModel(dependencies: dependencies, changes: NotificationCenter())
        await model.load()
        // The version's recomputation, if it was still to be done.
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

    /// While the profile is read, the appearance kept at the last launch; then the profile's, or Light without a profile.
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
