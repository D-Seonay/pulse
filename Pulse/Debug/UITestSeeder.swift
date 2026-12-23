#if DEBUG
import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// The starting data of a UI test (`-PulseSeed`). No effect when a profile already exists: on the second launch of a test that
/// keeps its store on disk, the data of the first launch stays as it is.
struct UITestSeeder: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let library: ContentLibrary
    let now: @Sendable () -> Date

    enum SeedError: Error {
        case missingTemplate(String)
    }

    func seed(_ seed: LaunchSeed) async throws {
        guard try await profiles.load() == nil else { return }
        switch seed {
        case .onboardedPPL: try await seedOnboardedPPL()
        }
    }

    /// A finished profile and the `ppl-3` template adopted the way onboarding does it: same default settings, same adoption.
    private func seedOnboardedPPL() async throws {
        let date = now()
        var profile = UserProfile(createdAt: date, updatedAt: date)
        profile.onboardingCompletedAt = date
        guard let template = library.programTemplate(id: "ppl-3") else { throw SeedError.missingTemplate("ppl-3") }
        let program = ProgramAdopter(library: library).adopt(
            template, equipment: profile.equipmentAccess, painAreas: profile.painAreas,
            restWeekdays: profile.restWeekdays, now: date)
        try await programs.save(program)
        profile.activeProgramID = program.id
        try await profiles.save(profile)
    }
}

extension AppDependencies {
    /// Creates the data requested by `-PulseSeed`, before the root reads the profile. Never in the real store: it needs one of the
    /// UI test stores (memory or disk).
    func applyLaunchSeed() async {
        guard let seed = launch.seed, launch.storeInMemory || launch.storeOnDisk else { return }
        let seeder = UITestSeeder(profiles: profiles, programs: programs, library: content, now: now)
        do {
            try await seeder.seed(seed)
        } catch {
            fatalError("Impossible de créer les données de départ du test : \(error)")
        }
    }
}
#endif
