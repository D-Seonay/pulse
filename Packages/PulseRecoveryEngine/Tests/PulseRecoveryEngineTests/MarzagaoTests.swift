import PulseRecoveryEngine
import Testing

/// Marzagao's equivalence on the Overload examples (`SPEC.md` §7.10).
struct MarzagaoTests {
    @Test func theOverloadExamplesGiveTheSameReps() {
        #expect(Marzagao.equivalentReps(from: 80, reps: 12, to: 82.5) == 10)
        #expect(Marzagao.equivalentReps(from: 100, reps: 6, to: 102.5) == 5)
        // Lateral raises: +2 kg on 10 kg leave 8 reps, where Epley would give 5.
        #expect(Marzagao.equivalentReps(from: 10, reps: 12, to: 12) == 8)
    }

    @Test func aBiggerJumpLeavesFewerReps() {
        #expect(Marzagao.equivalentReps(from: 80, reps: 12, to: 85) == 9)
    }

    @Test func theSameLoadKeepsTheSameReps() {
        #expect(Marzagao.equivalentReps(from: 80, reps: 8, to: 80) == 8)
    }

    @Test func aMuchHeavierLoadStillLeavesOneRep() {
        #expect(Marzagao.equivalentReps(from: 80, reps: 2, to: 150) == 1)
    }

    @Test func outsideItsDomainThereIsNoAnswer() {
        #expect(Marzagao.equivalentReps(from: 60, reps: 31, to: 62.5) == nil)
        #expect(Marzagao.equivalentReps(from: 0, reps: 12, to: 2.5) == nil)
        #expect(Marzagao.equivalentReps(from: 60, reps: 0, to: 62.5) == nil)
    }
}
