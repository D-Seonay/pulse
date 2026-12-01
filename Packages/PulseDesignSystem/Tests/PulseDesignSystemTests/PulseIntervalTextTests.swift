import PulseDomain
import Testing

@testable import PulseDesignSystem

@Suite("Textes du fractionné guidé")
struct PulseIntervalTextTests {
    @Test("une longueur d'effort à l'écran et à l'oral")
    func lengths() {
        #expect(PulseIntervalText.length(.meters(400)) == "400 m")
        #expect(PulseIntervalText.length(.meters(1_000)) == "1 km")
        #expect(PulseIntervalText.length(.meters(1_500)) == "1,5 km")
        #expect(PulseIntervalText.length(.seconds(45)) == "45 s")
        #expect(PulseIntervalText.length(.seconds(90)) == "1 min 30")
        #expect(PulseIntervalText.lengthSpoken(.meters(400)) == "400 mètres")
        #expect(PulseIntervalText.lengthSpoken(.meters(1_500)) == "1,5 kilomètre")
        #expect(PulseIntervalText.lengthSpoken(.meters(2_000)) == "2 kilomètres")
        #expect(PulseIntervalText.lengthSpoken(.seconds(90)) == "1 minute 30")
    }

    @Test("le résumé d'un fractionné, avec ou sans échauffement ni retour au calme")
    func summaries() {
        #expect(PulseIntervalText.summary(.standard) == "10 min + 6 × 400 m, récup 1 min 30 + 10 min")
        let bare = IntervalWorkout(warmupMinutes: 0, repetitions: 4, effort: .seconds(180), recoverySeconds: 0, cooldownMinutes: 0)
        #expect(PulseIntervalText.summary(bare) == "4 × 3 min")
        #expect(PulseIntervalText.summarySpoken(.standard)
            == "Échauffement 10 minutes, 6 fois 400 mètres, récupération 1 minute 30, retour au calme 10 minutes")
        #expect(PulseIntervalText.summarySpoken(bare) == "4 fois 3 minutes")
    }

    @Test("le nom d'un bloc")
    func blockTitles() {
        let effort = IntervalBlock(kind: .effort, repetition: 3, length: .meters(400))
        #expect(PulseIntervalText.title(effort, repetitions: 8) == "Effort 3/8")
        #expect(PulseIntervalText.titleSpoken(effort, repetitions: 8) == "Effort 3 sur 8")
        let recovery = IntervalBlock(kind: .recovery, repetition: 3, length: .seconds(90))
        #expect(PulseIntervalText.title(recovery, repetitions: 8) == "Récupération")
        #expect(PulseIntervalText.title(IntervalBlock(kind: .warmup, repetition: 0, length: .seconds(600)), repetitions: 8)
            == "Échauffement")
        #expect(PulseIntervalText.titleSpoken(IntervalBlock(kind: .cooldown, repetition: 0, length: .seconds(600)), repetitions: 8)
            == "Retour au calme")
    }
}
