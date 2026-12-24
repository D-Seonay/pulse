import PulseDomain
import SwiftUI
import Testing

@testable import PulseDesignSystem

/// The load bar and the muscle map, in tinted, clear or standby widgets: shape and opacity replace color.

@Test func loadBarDotsFollowTheZoneBounds() {
    #expect(LoadGaugeBar.zone(for: 0.1) == .underTraining)
    #expect(LoadGaugeBar.zone(for: 0.2) == .optimal)
    #expect(LoadGaugeBar.zone(for: 0.59) == .optimal)
    #expect(LoadGaugeBar.zone(for: 0.6) == .elevated)
    #expect(LoadGaugeBar.zone(for: 0.78) == .risk)
    #expect(LoadGaugeBar.zone(for: 1) == .risk)
}

@Test func theSignalOnlyLightsUpInsideTheRisk() {
    #expect(LoadGaugeBar.color(for: .risk, lit: true) == PulsePalette.signal)
    for zone in LoadGaugeBar.Zone.allCases {
        #expect(LoadGaugeBar.color(for: zone, lit: false) != PulsePalette.signal, "\(zone)")
    }
    for zone in [LoadGaugeBar.Zone.underTraining, .optimal, .elevated] {
        #expect(LoadGaugeBar.color(for: zone, lit: true) != PulsePalette.signal, "\(zone)")
    }
}

/// In monochrome, each zone keeps its own shape or opacity: ring, solid dot, faded dot, square.
@Test func monochromeLoadZonesStayDistinct() {
    #expect(LoadGaugeBar.shape(for: .underTraining, monochrome: true) == .ring)
    #expect(LoadGaugeBar.shape(for: .optimal, monochrome: true) == .disc)
    #expect(LoadGaugeBar.shape(for: .elevated, monochrome: true) == .disc)
    #expect(LoadGaugeBar.shape(for: .risk, monochrome: true) == .square)
    #expect(LoadGaugeBar.shape(for: .risk, monochrome: false) == .disc)
    let optimal = LoadGaugeBar.opacity(for: .optimal, lit: true, monochrome: true)
    let elevated = LoadGaugeBar.opacity(for: .elevated, lit: true, monochrome: true)
    #expect(elevated < optimal)
    #expect(LoadGaugeBar.opacity(for: .elevated, lit: true, monochrome: false) == 1)
}

@Test func unlitLoadDotsStayPalerThanLitOnes() {
    for zone in LoadGaugeBar.Zone.allCases {
        for monochrome in [false, true] {
            let lit = LoadGaugeBar.opacity(for: zone, lit: true, monochrome: monochrome)
            let unlit = LoadGaugeBar.opacity(for: zone, lit: false, monochrome: monochrome)
            #expect(unlit < lit, "\(zone), monochrome \(monochrome)")
        }
    }
}

/// In monochrome, the muscle map stacks from the body to the muted regions, then to levels 1 to 4.
@Test func monochromeMuscleMapLayersStack() {
    let levels: [MuscleMapRegion: Int] = [.chest: 4, .triceps: 1, .frontDeltoid: 2]
    let body = MuscleMapView.monochromeOpacity(for: nil, levels: levels) ?? 0
    let off = MuscleMapView.monochromeOpacity(for: .biceps, levels: levels) ?? 0
    let first = MuscleMapView.monochromeOpacity(for: .triceps, levels: levels) ?? 0
    let maximum = MuscleMapView.monochromeOpacity(for: .chest, levels: levels) ?? 0
    #expect(body < off)
    #expect(off < first)
    #expect(first < maximum)
    #expect(maximum == 1)
    #expect(MuscleMapView.monochromeOpacity(for: .upperChest, levels: levels) == nil, "Une surimpression éteinte ne se dessine pas")
    #expect(MuscleMapView.monochromeOpacity(for: .frontDeltoid, levels: levels) != nil)
}
