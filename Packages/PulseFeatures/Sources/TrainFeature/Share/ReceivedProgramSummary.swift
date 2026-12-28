import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// What the sheet of a received program shows (design of 2026-12-26, §7.2): the names as the sender wrote them, the
/// exercises as the receiver's catalog names them, in the receiver's language.
public struct ReceivedProgramSummary: Sendable, Equatable {
    /// A line of the week or of a day: a title, what goes on its right, and the two said in words.
    public struct Row: Sendable, Equatable {
        public var title: String
        /// Empty for a run, whose title already carries its goal.
        public var detail: String
        public var spoken: String
    }

    /// A routine with its exercises, or a run with its one line.
    public struct Day: Sendable, Equatable, Identifiable {
        public var id: UUID
        public var name: String
        public var rows: [Row]
        public var isRun: Bool
    }

    public var name: String
    /// « 4 séances par semaine »; `nil` when the week has no training day.
    public var sessionsLine: String?
    /// From Monday to Sunday: the day's routine or run, or « Repos ».
    public var week: [Row]
    /// In the order of the program.
    public var days: [Day]
    /// The exercises a save will create, then what the link names that this version leaves out.
    public var notices: [String]
    /// True when the user has an active program: the sheet says it stays in their programs.
    public var mentionsCurrentProgram: Bool
}

extension ReceivedProgramSummary {
    /// `received` as the sheet shows it. `createdExercises` is the number of the sender's exercises a save adds to the
    /// user's: those the user does not already have.
    static func make(_ received: ReceivedProgram, library: ContentLibrary, createdExercises: Int,
                     hasActiveProgram: Bool) -> ReceivedProgramSummary {
        let program = received.program
        // The rows of the link point to the sender's exercises as they were read: a save may then reuse the user's.
        let directory = ExerciseDirectory(library: library, userExercises: received.customExercises)
        let assigned = Weekday.allCases.map { day(on: $0, in: program) }
        let trainingDays = assigned.compactMap { $0 }.count
        return ReceivedProgramSummary(
            name: program.name,
            sessionsLine: trainingDays > 0 ? TrainText.sessionsPerWeek(trainingDays) : nil,
            week: zip(Weekday.allCases, assigned).map(weekRow),
            days: program.days.sorted { $0.order < $1.order }.map { summary(of: $0, directory: directory) },
            notices: TrainText.receivedNotices(createdExercises: createdExercises, droppedExercises: received.droppedExercises,
                                               droppedRuns: received.droppedDays),
            mentionsCurrentProgram: hasActiveProgram)
    }

    /// The routine or the run the week places on `weekday`; `nil` on a rest day.
    private static func day(on weekday: Weekday, in program: Program) -> RoutineDay? {
        guard program.weekLayout.indices.contains(weekday.index), let id = program.weekLayout[weekday.index] else { return nil }
        return program.days.first { $0.id == id }
    }

    /// « Lundi » and « Haut », or « Repos »; said « lundi : Haut ».
    private static func weekRow(_ weekday: Weekday, _ day: RoutineDay?) -> Row {
        let name = day?.name ?? String(localized: "Repos", bundle: .module)
        return Row(title: weekday.trainName.localizedCapitalized, detail: name,
                   spoken: String(localized: "\(weekday.trainName) : \(name)", bundle: .module))
    }

    private static func summary(of day: RoutineDay, directory: ExerciseDirectory) -> Day {
        guard day.kind == .strength else {
            let run = Row(title: TrainText.runSummary(day), detail: "", spoken: TrainText.runSummarySpoken(day))
            return Day(id: day.id, name: day.name, rows: [run], isRun: true)
        }
        let rows = day.exercises.sorted { $0.order < $1.order }.map { exercise in
            let info = directory.info(exercise.exercise)
            let name = info?.name ?? String(localized: "Exercice inconnu", bundle: .module)
            let tracksDuration = info?.tracksDuration ?? false
            return Row(title: name, detail: TrainText.routineExerciseVolume(exercise, tracksDuration: tracksDuration),
                       spoken: TrainText.rowSpoken(
                           title: name, detail: TrainText.routineExerciseVolumeSpoken(exercise, tracksDuration: tracksDuration)))
        }
        return Day(id: day.id, name: day.name, rows: rows, isRun: false)
    }
}
