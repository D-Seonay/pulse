import Foundation
import PhotosFeature
@testable import PlanningFeature
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

/// The Photos section of an activity detail: a Pulse run has one, an Apple Health workout does not.
@MainActor
struct ActivityDetailPhotosTests {
    @Test func activityDetailHidesPhotosForAppleHealth() async throws {
        let fixture = PlanningFixture(withPhotos: true)
        let health = try await fixture.log(day: 17, hour: 7, kind: .run, meters: 8_200, source: .appleHealth)
        let pulse = try await fixture.log(day: 16, hour: 7, kind: .run, meters: 5_000, source: .pulse)

        let healthModel = ActivityDetailModel(environment: fixture.environment, sessionID: health.id)
        await healthModel.load()
        #expect(healthModel.session != nil)
        #expect(healthModel.photos == nil)

        let pulseModel = ActivityDetailModel(environment: fixture.environment, sessionID: pulse.id)
        #expect(pulseModel.photos == nil)
        // A photo already taken under the run's identifier is read back by the section model.
        _ = try await fixture.photos.add(TestImages.jpeg(), to: pulse.id)
        await pulseModel.load()
        let photos = try #require(pulseModel.photos)
        await photos.load()
        #expect(photos.photos.count == 1)
    }

    @Test func activityDetailHasNoPhotosWithoutService() async throws {
        let fixture = PlanningFixture()
        let run = try await fixture.log(day: 16, hour: 7, kind: .run, meters: 5_000, source: .pulse)
        let model = ActivityDetailModel(environment: fixture.environment, sessionID: run.id)
        await model.load()
        #expect(model.session != nil)
        #expect(model.photos == nil)
    }
}
