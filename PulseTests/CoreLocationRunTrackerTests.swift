import Foundation
@testable import Pulse
import PulseDomain
import Testing

/// Ce que le suivi tire d'une mise à jour de CoreLocation (issue #206) : « immobile » n'est pas « indisponible ».
@Suite struct CoreLocationRunTrackerTests {
    private let point = RunTrackPoint(timestamp: Date(timeIntervalSince1970: 1_793_000_000), latitude: 48.85, longitude: 2.35,
                                      altitude: nil, horizontalAccuracy: 5, verticalAccuracy: nil)

    @Test func aPositionIsDeliveredAndStationarySaidAfterIt() {
        #expect(CoreLocationRunTracker.events(point: point, stationary: false, unavailable: false) == [.point(point)])
        #expect(CoreLocationRunTracker.events(point: point, stationary: true, unavailable: false) == [.point(point), .stationary])
    }

    @Test func anUpdateWithoutPositionSaysWhy() {
        #expect(CoreLocationRunTracker.events(point: nil, stationary: true, unavailable: false) == [.stationary])
        #expect(CoreLocationRunTracker.events(point: nil, stationary: false, unavailable: true) == [.unavailable])
        #expect(CoreLocationRunTracker.events(point: nil, stationary: true, unavailable: true) == [.unavailable])
        #expect(CoreLocationRunTracker.events(point: nil, stationary: false, unavailable: false).isEmpty)
    }
}
