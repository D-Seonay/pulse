@testable import OnboardingFeature
import PulseDomain
import Testing

/// The checklist shown while the nights are read: one line per signal read, then the score, ticked as progress comes in.
struct OnboardingReadingChecklistTests {
    @Test func oneLinePerSignalThenTheScore() {
        let items = ReadingChecklist.items
        #expect(items.count == NightSignal.allCases.count + 1)
        #expect(items.map(\.id) == NightSignal.allCases.map(\.rawValue) + ["score"])
        #expect(items.map(\.title) == [
            "Variabilité cardiaque", "Fréquence au repos", "Ton sommeil", "Ton cœur pendant la nuit", "Ta récupération ce matin"
        ])
    }

    @Test func nothingIsTickedBeforeTheFirstSignalIsRead() {
        #expect(ReadingChecklist.doneCount(progress: 0) == 0)
        #expect(ReadingChecklist.doneCount(progress: 0.1) == 0)
    }

    /// The same steps as `NightHistory.refresh`: each reported value ticks exactly one more line.
    @Test func eachReportedStepTicksOneMoreLine() {
        let signals = NightSignal.allCases.count
        for index in 0..<signals {
            let reported = Double(index + 1) / Double(signals + 1)
            #expect(ReadingChecklist.doneCount(progress: reported) == index + 1)
        }
        #expect(ReadingChecklist.doneCount(progress: 1) == signals + 1)
    }

    @Test func progressPastTheEndTicksEverythingOnce() {
        #expect(ReadingChecklist.doneCount(progress: 1.5) == ReadingChecklist.items.count)
    }
}
