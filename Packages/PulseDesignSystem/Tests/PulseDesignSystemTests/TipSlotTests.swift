import Testing

@testable import PulseDesignSystem

@Test func anEmptySlotAllowsAnyTip() {
    let slot = TipSlot()
    #expect(slot.allows("pulse.tip.swipeSet"))
    #expect(slot.allows("pulse.tip.liveActivity"))
}

@Test func theFirstTipShownKeepsTheSlotForTheOpening() {
    var slot = TipSlot()
    slot.claim("pulse.tip.swipeSet")
    #expect(slot.allows("pulse.tip.swipeSet"))
    #expect(!slot.allows("pulse.tip.liveActivity"))
}

@Test func claimingAgainDoesNotHandTheSlotToAnotherTip() {
    var slot = TipSlot()
    slot.claim("pulse.tip.chartSelection")
    slot.claim("pulse.tip.records")
    #expect(slot.allows("pulse.tip.chartSelection"))
    #expect(!slot.allows("pulse.tip.records"))
}
