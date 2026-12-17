import Foundation
import PulseDomain
@testable import RunFeature
import Testing

/// What is left of the run's goal, under the progress bar: time or distance left, then « Objectif atteint ».
struct RunGoalTextTests {
    @Test func aTimeGoalSaysTheTimeLeft() {
        let launch = RunLaunch(title: "Footing facile", targetMinutes: 30)
        #expect(RunText.goalLeft(launch, movingSeconds: 1_455, distanceMeters: 4_380) == "reste 5:45")
        #expect(RunText.goalLeftSpoken(launch, movingSeconds: 1_455, distanceMeters: 4_380) == "Reste 5 minutes 45")
    }

    @Test func aDistanceGoalSaysTheDistanceLeft() {
        let launch = RunLaunch(title: "Sortie longue", targetKm: 10)
        #expect(RunText.goalLeft(launch, movingSeconds: 2_000, distanceMeters: 9_380) == "reste 0,62 km")
        #expect(RunText.goalLeftSpoken(launch, movingSeconds: 2_000, distanceMeters: 9_380) == "Reste 0,6 kilomètre")
    }

    @Test func aReachedGoalSaysSo() {
        let launch = RunLaunch(title: "Footing facile", targetMinutes: 30)
        #expect(RunText.goalLeft(launch, movingSeconds: 1_800, distanceMeters: nil) == "Objectif atteint")
        #expect(RunText.goalLeft(launch, movingSeconds: 2_400, distanceMeters: nil) == "Objectif atteint")
    }

    @Test func noGoalOrNoDistanceSaysNothing() {
        #expect(RunText.goalLeft(RunLaunch(title: "Course libre"), movingSeconds: 600, distanceMeters: 2_000) == nil)
        #expect(RunText.goalLeft(RunLaunch(title: "Sortie", targetKm: 10), movingSeconds: 600, distanceMeters: nil) == nil)
    }
}
