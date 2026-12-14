import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// L'écran « Pourquoi » quand la douleur du check-in ferme la hausse de charge (#273).
struct WhyPainHoldTests {
    private typealias Change = WhyContent.Change

    private let benchIncrease = SessionAdjustment(
        kind: .load, reason: "Développé couché : +2,5 kg sur 4 séries, 10 répétitions atteintes la dernière fois", value: 2.5)

    private func pills(_ content: WhyContent) -> [String] {
        content.changes.map(\.pill)
    }

    /// Un score optimal mesuré avec « Douleur aiguë » au check-in : la hausse est fermée et `LoadPreview` ne rend rien ; l'écran
    /// dit pourquoi les charges restent celles de la dernière fois.
    @Test func anAcutePainAtTheCheckInSaysWhyTheLoadsStay() throws {
        let checkIn = WhyFixture.checkIn(sleep: 4, pain: 0, motivation: 4, score: 65)
        let optimal = try WhyFixture.content(WhyFixture.recovery(score: 95), checkIn: checkIn, loadAdjustments: nil)
        #expect(optimal.changes.last == Change(pill: "=", title: "Charges de la dernière fois : douleur aiguë au check-in",
                                               detail: nil))
        let normal = try WhyFixture.content(WhyFixture.recovery(score: 75), checkIn: checkIn, loadAdjustments: nil)
        #expect(normal.changes.last?.title == "Charges de la dernière fois : douleur aiguë au check-in")
        #expect(!normal.changes.contains { $0.title == "Charges inchangées" })
    }

    /// Une baisse du jour se dit toujours, après la ligne de la douleur.
    @Test func anAcutePainKeepsTheDropsOfTheDay() throws {
        let checkIn = WhyFixture.checkIn(sleep: 4, pain: 0, motivation: 4, score: 65)
        let drop = SessionAdjustment(kind: .load, reason: "Développé couché — Plateau : −10 %", value: -7.5)
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95), checkIn: checkIn, loadAdjustments: [drop])
        #expect(Array(pills(content).suffix(2)) == ["=", "\u{2212}7,5"])
        #expect(content.changes.dropLast().last?.title == "Charges de la dernière fois : douleur aiguë au check-in")
    }

    /// « Marquées » ferme la hausse d'un score estimé, pas d'un score mesuré.
    @Test func aMarkedPainOnlyHoldsTheLoadsOfAnEstimatedScore() throws {
        let checkIn = WhyFixture.checkIn(sleep: 4, pain: 1, motivation: 4, score: 74)
        let estimated = try WhyFixture.content(WhyFixture.estimated(score: 74), checkIn: checkIn, loadAdjustments: nil)
        #expect(estimated.changes.last?.title == "Charges de la dernière fois : douleurs marquées au check-in")
        let measured = try WhyFixture.content(WhyFixture.recovery(score: 95), checkIn: checkIn, loadAdjustments: [benchIncrease])
        #expect(pills(measured).last == "+2,5")
        #expect(!measured.changes.contains { $0.title.hasSuffix("au check-in") })
    }

    /// Adaptation coupée : la douleur ne ferme rien, l'écran ne le dit pas.
    @Test func anAcutePainSaysNothingWithoutAdaptation() throws {
        let checkIn = WhyFixture.checkIn(sleep: 4, pain: 0, motivation: 4, score: 65)
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95), checkIn: checkIn, loadAdjustments: [benchIncrease],
                                             adaptationEnabled: false)
        #expect(pills(content).last == "+2,5")
    }
}
