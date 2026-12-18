import Foundation
import PulseDomain
import PulseLocaleTesting
@testable import StatsFeature
import Testing

/// The VO2 max curve of the fitness age detail, said in words.
@Test func theVO2MaxCurveSaysItsRange() {
    let samples = [TimedSample(date: Date(timeIntervalSince1970: 0), value: 44.84),
                   TimedSample(date: Date(timeIntervalSince1970: 86_400), value: 46.52)]
    #expect(FitnessAgeText.curveSpoken(samples) == "Courbe de 2 mesures, entre 44,8 et 46,5")
}
