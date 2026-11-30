import PulseServices
@testable import StatsFeature
import Testing

/// Quand les astuces des Stats deviennent éligibles (issue #100).
@Suite struct StatsTipsTests {
    /// Le doigt sur un graphique : sur Charge ou Biométrie, dès qu'une courbe a deux points à choisir.
    @Test func chartTipNeedsAChartWithTwoPoints() {
        #expect(StatsTipRules.chartSelection(view: .load, longestSeries: 2))
        #expect(StatsTipRules.chartSelection(view: .biometry, longestSeries: 12))
        #expect(!StatsTipRules.chartSelection(view: .load, longestSeries: 1))
        #expect(!StatsTipRules.chartSelection(view: .records, longestSeries: 12))
        #expect(!StatsTipRules.chartSelection(view: .muscles, longestSeries: 12))
    }

    /// Toucher ou garder le doigt sur un record : sur la vue Records, dès qu'une ligne de force ou un record récent existe.
    @Test func recordsTipNeedsARecordToTouch() {
        #expect(StatsTipRules.records(view: .records, rows: 1))
        #expect(!StatsTipRules.records(view: .records, rows: 0))
        #expect(!StatsTipRules.records(view: .load, rows: 3))
        #expect(StatsTipRules.recordRows(RecordStats(strength: [], runs: [], recent: [])) == 0)
    }

    /// Le geste fait ferme l'astuce qui l'explique : un point choisi sur un graphique, un record ouvert.
    @Test func eachGestureClosesItsOwnTip() {
        #expect(StatsTips.tip(for: .selectChart).id == "pulse.tip.chartSelection")
        #expect(StatsTips.tip(for: .openRecord).id == "pulse.tip.records")
    }

    @Test func everyStatsTipCanBeReviewed() {
        #expect(StatsTips.all.map(\.id) == ["pulse.tip.chartSelection", "pulse.tip.records"])
    }
}
