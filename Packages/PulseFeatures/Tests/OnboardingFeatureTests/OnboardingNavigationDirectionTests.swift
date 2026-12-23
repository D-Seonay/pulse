@testable import OnboardingFeature
import Testing

@MainActor
struct OnboardingNavigationDirectionTests {
    /// The screen transition slides in from the side the step comes from: going back, then forward again.
    @Test func theModelRemembersWhichWayTheLastMoveWent() async {
        let fixture = OnboardingFixture()
        let model = fixture.makeModel()
        await model.start()
        #expect(!model.movedBack)
        await model.begin()
        #expect(!model.movedBack)
        model.goBack()
        #expect(model.movedBack)
        await model.begin()
        #expect(!model.movedBack)
    }
}
