import Foundation
@testable import PulseDomain
import Testing

@Suite("Domain photo types")
struct PhotoTypesTests {
    @Test("poses are displayed in the order front, side, back")
    func bodyPosesAreOrderedFrontSideBack() {
        #expect(BodyPose.allCases == [.front, .side, .back])
    }

    @Test("a session photo survives a JSON round trip")
    func sessionPhotoRoundTripsThroughJSON() throws {
        let photo = SessionPhoto(
            id: UUID(), sessionID: UUID(), order: 2,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
        )
        let data = try JSONEncoder().encode(photo)
        let decoded = try JSONDecoder().decode(SessionPhoto.self, from: data)
        #expect(decoded == photo)
    }

    @Test("a session accepts six photos at most")
    func maxPerSessionIsSix() {
        #expect(SessionPhoto.maxPerSession == 6)
    }
}
