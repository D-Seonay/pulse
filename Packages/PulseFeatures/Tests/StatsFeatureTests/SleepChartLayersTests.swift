import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
@testable import StatsFeature
import Testing

/// The slices of the sleep bars and the legend: it names only what is drawn over the period.
struct SleepChartLayersTests {
    private static let day = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func point(_ offset: Int, asleep: Double, deep: Double?, core: Double? = nil, rem: Double? = nil,
                       unspecified: Double? = nil) -> SleepPoint {
        SleepPoint(date: Self.day.addingTimeInterval(Double(offset) * 86_400), asleepMinutes: asleep, deepMinutes: deep,
                   coreMinutes: core, remMinutes: rem, unspecifiedMinutes: unspecified)
    }

    private func labels(_ points: [SleepPoint]) -> [String] {
        SleepChartLayers.legend(of: points).map(\.label)
    }

    @Test func stagedBarStacksItsStagesFromTheBottom() {
        let layers = SleepChartLayers.layers(of: point(0, asleep: 480, deep: 60, core: 300, rem: 120))
        #expect(layers.map(\.kind) == [.stage(.deep), .stage(.core), .stage(.rem)])
        #expect(layers.map(\.start) == [0, 1, 6])
        #expect(layers.map(\.end) == [1, 6, 8])
    }

    @Test func unstagedBarKeepsTheInkSplitAndDropsEmptyLayers() {
        #expect(SleepChartLayers.layers(of: point(0, asleep: 420, deep: 60)).map(\.kind) == [.deepInk, .otherInk])
        #expect(SleepChartLayers.layers(of: point(0, asleep: 420, deep: nil)).map(\.kind) == [.otherInk])
        #expect(SleepChartLayers.layers(of: point(0, asleep: 420, deep: 0)).map(\.kind) == [.otherInk])
    }

    @Test func legendOfOnlyStagedBarsNamesTheirStages() {
        #expect(labels([point(0, asleep: 480, deep: 60, core: 300, rem: 120)]) == ["Profond", "Léger", "Paradoxal"])
    }

    /// A single bar with stages among bars without stages: the legend names its stages, then the rest of the bars without
    /// stages. Their deep sleep, solid like that of the bars with stages, has no entry of its own.
    @Test func mixedPeriodNamesEachPatternOnce() {
        let points = [point(0, asleep: 480, deep: 60, core: 300, rem: 120), point(1, asleep: 420, deep: 70)]
        #expect(labels(points) == ["Profond", "Léger", "Paradoxal", "Autres phases"])
        let withUnstaged = [point(0, asleep: 480, deep: 60, core: 280, rem: 120, unspecified: 20), point(1, asleep: 420, deep: 70)]
        #expect(labels(withUnstaged) == ["Profond", "Léger", "Paradoxal", "Sans phase"])
    }

    /// Each slice has the pattern of its stage, the same as on the Night screen; no legend entry shares its pattern.
    @Test func layersCarryTheStagePatterns() {
        #expect(SleepLayerKind.stage(.deep).pattern == .solid)
        #expect(SleepLayerKind.stage(.core).pattern == .dots)
        #expect(SleepLayerKind.stage(.rem).pattern == .hatch)
        #expect(SleepLayerKind.stage(.asleepUnspecified).pattern == .faded)
        #expect(SleepLayerKind.deepInk.pattern == .solid && SleepLayerKind.otherInk.pattern == .faded)
        let legend = SleepChartLayers.legend(of: [point(0, asleep: 480, deep: 60, core: 280, rem: 120, unspecified: 20),
                                                  point(1, asleep: 420, deep: 70)])
        #expect(Set(legend.map(\.pattern)).count == legend.count)
    }

    @Test func legendLeavesOutAStageNoBarDraws() {
        let points = [point(0, asleep: 400, deep: 60, core: 340, rem: 0), point(1, asleep: 420, deep: 80, core: 340, rem: nil)]
        #expect(labels(points) == ["Profond", "Léger"])
    }

    @Test func legendNamesTheUnstagedRestOnlyWhenDrawn() {
        #expect(labels([point(0, asleep: 480, deep: 60, core: 280, rem: 120, unspecified: 20)])
            == ["Profond", "Léger", "Paradoxal", "Sans phase"])
        #expect(labels([point(0, asleep: 480, deep: 60, core: 300, rem: 120, unspecified: 0)])
            == ["Profond", "Léger", "Paradoxal"])
    }

    /// 20 seconds without a stage on average round to 0 min: no slice and no legend entry, like the bar sentence.
    @Test func aFewUnstagedSecondsAreNeitherDrawnNorNamed() {
        let barely = point(0, asleep: 480, deep: 60, core: 299.67, rem: 120, unspecified: 0.33)
        #expect(SleepChartLayers.layers(of: barely).map(\.kind) == [.stage(.deep), .stage(.core), .stage(.rem)])
        #expect(labels([barely]) == ["Profond", "Léger", "Paradoxal"])
    }

    @Test func unstagedPeriodWithoutDeepNamesOnlyTheRest() {
        #expect(labels([point(0, asleep: 420, deep: nil), point(1, asleep: 400, deep: nil)]) == ["Autres phases"])
        #expect(labels([point(0, asleep: 420, deep: 60)]) == ["Profond", "Autres phases"])
    }

    /// A night at 0 min draws nothing and is not in the legend, but keeps an empty mark for VoiceOver.
    @Test func emptyBarKeepsOneAccessibleMarkOutOfTheLegend() {
        let empty = point(0, asleep: 0, deep: nil)
        #expect(SleepChartLayers.layers(of: empty).isEmpty)
        #expect(SleepChartLayers.marks(of: empty) == [SleepLayer(kind: .otherInk, start: 0, end: 0)])
        #expect(labels([empty]).isEmpty)
        let full = point(1, asleep: 420, deep: 60)
        #expect(SleepChartLayers.marks(of: full) == SleepChartLayers.layers(of: full))
    }

    @Test func emptyPeriodHasNoLegend() {
        #expect(labels([]).isEmpty)
    }
}
