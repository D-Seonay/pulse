import Foundation
import PulseContent
import PulseDomain
import PulseServices
@testable import TrainFeature

/// Links and programs for the tests of a received program.
enum ReceivedProgramSamples {
    struct NotAProgram: Error {}

    /// The example of the design (2026-12-26, §5.2): « Haut / Bas », four training days a week, a custom exercise
    /// (« Tirage maison ») and a run.
    static let example = """
        v1.RU9BTsMwEPxKtOcNOKGtio89II4cuEU-OMZKI7mOsWOgivJ3xkopF69nd2Z2diFPkl51nqvH6qQTMX2T7AT77Bw3W7mhVjF9YLjcNWD_oNFRb7051yHa\
        lOpex946R7zjAzeCj9y0QjE8nwps9nx82PNBKLXyZrXt3ZxCTuc6BwK5CPE839Z3XVEjRIeB-Cvq3-ZlmubRD7CKJBe6omV1ugJfSO7EuiK_ued_H6MebHXR\
        Y5o8OAEkcnouURL-OGo0NiSCyn5iZnTvbCFqgC8b59Fo95bLpRQH9HIINgKMHlta3EgxkUR8MhPJOWa7qvUX
        """

    private static var reader: ProgramLinkReader { ProgramLinkReader(library: .bundled) }
    private static var now: Date { TrainClock.date(day: 2, hour: 9) }

    /// What the reader makes of `fragment`.
    static func received(_ fragment: String = example) throws -> ReceivedProgram {
        guard case .program(let received) = reader.read(fragment: fragment, now: now) else { throw NotAProgram() }
        return received
    }

    /// What the reader makes of a link that says `content`.
    static func received(_ content: SharedProgram) throws -> ReceivedProgram {
        guard let received = reader.receive(content, now: now) else { throw NotAProgram() }
        return received
    }

    /// A row of 4 × 6–10, RPE 8, 2 minutes of rest: the bench press unless `reference` names another exercise.
    static func row(_ reference: SharedProgramExercise.Reference = .catalog("bench-press-barbell"), sets: Int = 4, _ repsMin: Int = 6,
                    _ repsMax: Int = 10, targets: [SetTarget]? = nil) -> SharedProgramExercise {
        SharedProgramExercise(reference: reference, sets: sets, repsMin: repsMin, repsMax: repsMax, targetRPE: 8, restSeconds: 120,
                              setTargets: targets)
    }

    /// A custom exercise as a link describes it.
    static func custom(_ name: String, timed: Bool = false) -> SharedCustomExercise {
        SharedCustomExercise(name: name, primaryMuscle: .lats, equipment: .cable, pattern: .verticalPull, region: .upper,
                             tracksDuration: timed, incrementKg: 2.5, restSeconds: 90)
    }
}
