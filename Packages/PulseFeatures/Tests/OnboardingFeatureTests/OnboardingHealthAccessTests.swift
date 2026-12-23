import Foundation
import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

/// The onboarding Apple Health step and the access request that it remembers or not.
@MainActor
struct OnboardingHealthAccessTests {
    /// « Autoriser » remembers that the access request was made; « Plus tard » and a failed request leave it to do:
    /// Settings and the check-in banner will offer « Connecter Apple Santé ».
    @Test func onlyAnAllowedHealthStepRemembersTheRequest() async {
        let allowed = OnboardingFixture()
        let allowing = allowed.makeModel()
        await allowing.start()
        await allowing.allowHealth()
        #expect(allowed.environment.once.hasHappened(.healthAccessRequest))

        let skipped = OnboardingFixture()
        let skipping = skipped.makeModel()
        await skipping.start()
        await skipping.skipHealth()
        #expect(!skipped.environment.once.hasHappened(.healthAccessRequest))

        let unavailable = OnboardingFixture(health: UnavailableHealthSource())
        let failing = unavailable.makeModel()
        await failing.start()
        await failing.allowHealth()
        #expect(failing.step == .profile)
        #expect(!unavailable.environment.once.hasHappened(.healthAccessRequest))
    }
}
