import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

/// The spoken step and the Live Activity detail of a mixed day, in both languages.
struct MixedTextTests {
    private let run = MixedStep(exerciseID: "running", target: .meters(1_000))
    private let shortRun = MixedStep(exerciseID: "running", target: .meters(500))
    private let sled = MixedStep(exerciseID: "sled-push", target: .meters(50), loadKg: 102)
    private let wallBalls = MixedStep(exerciseID: "wall-balls", target: .reps(100), loadKg: 6)
    private let hold = MixedStep(exerciseID: "plank", target: .seconds(60))

    @Test func stepsAreSpokenInFrench() {
        #expect(MixedText.spoken(name: "Course", step: run) == "Course, 1 kilomètre")
        #expect(MixedText.spoken(name: "Course", step: shortRun) == "Course, 500 mètres")
        #expect(MixedText.spoken(name: "Sled push", step: sled) == "Sled push, 50 mètres")
        #expect(MixedText.spoken(name: "Wall balls", step: wallBalls) == "Wall balls, 100 répétitions")
        #expect(MixedText.spoken(name: "Gainage", step: hold) == "Gainage, 60 secondes")
    }

    @Test func stepsAreSpokenInEnglish() {
        AppLanguage.inEnglish {
            #expect(MixedText.spoken(name: "Run", step: run) == "Run, 1 kilometer")
            #expect(MixedText.spoken(name: "Run", step: shortRun) == "Run, 500 meters")
            #expect(MixedText.spoken(name: "Wall balls", step: wallBalls) == "Wall balls, 100 reps")
            #expect(MixedText.spoken(name: "Plank", step: hold) == "Plank, 60 seconds")
        }
    }

    @Test func theDetailShowsTheTargetAndTheLoad() {
        #expect(MixedText.detail(run) == "1 km")
        #expect(MixedText.detail(shortRun) == "500 m")
        #expect(MixedText.detail(sled) == "50 m · 102 kg")
        #expect(MixedText.detail(wallBalls) == "100 rép. · 6 kg")
        #expect(MixedText.detail(hold) == "60 s")
        AppLanguage.inEnglish {
            #expect(MixedText.detail(wallBalls) == "100 reps · 6 kg")
        }
    }
}
