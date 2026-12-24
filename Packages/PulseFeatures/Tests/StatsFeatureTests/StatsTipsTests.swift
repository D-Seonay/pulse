import PulseServices
@testable import StatsFeature
import Testing

/// When the Stats tips become eligible (issue #100).
@Suite struct StatsTipsTests {
    /// Finger on a chart: on Load or Biometrics, as soon as a curve has two points to choose from.
    @Test func chartTipNeedsAChartWithTwoPoints() {
        #expect(StatsTipRules.chartSelection(view: .load, longestSeries: 2))
        #expect(StatsTipRules.chartSelection(view: .biometry, longestSeries: 12))
        #expect(!StatsTipRules.chartSelection(view: .load, longestSeries: 1))
        #expect(!StatsTipRules.chartSelection(view: .records, longestSeries: 12))
        #expect(!StatsTipRules.chartSelection(view: .muscles, longestSeries: 12))
    }

    /// Touching or holding a record: on the Records view, as soon as a strength row or a recent record exists.
    @Test func recordsTipNeedsARecordToTouch() {
        #expect(StatsTipRules.records(view: .records, rows: 1))
        #expect(!StatsTipRules.records(view: .records, rows: 0))
        #expect(!StatsTipRules.records(view: .load, rows: 3))
        #expect(StatsTipRules.recordRows(RecordStats(strength: [], runs: [], recent: [])) == 0)
    }

    /// The gesture done closes the tip that explains it: a point chosen on a chart, a record opened.
    @Test func eachGestureClosesItsOwnTip() {
        #expect(StatsTips.tip(for: .selectChart).id == "pulse.tip.chartSelection")
        #expect(StatsTips.tip(for: .openRecord).id == "pulse.tip.records")
    }

    @Test func everyStatsTipCanBeReviewed() {
        #expect(StatsTips.all.map(\.id) == ["pulse.tip.chartSelection", "pulse.tip.records"])
    }
}
