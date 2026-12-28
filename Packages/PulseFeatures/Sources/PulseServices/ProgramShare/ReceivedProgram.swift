import Foundation
import PulseDomain

/// A program read from a link, ready to be shown and then saved: nothing of it is stored yet.
public struct ReceivedProgram: Sendable, Equatable {
    /// Under identifiers of its own, without a template, a block or an archive flag, and within the bounds of the editor.
    public var program: Program
    /// The custom exercises of the sender the program uses, in the order of the link, under the identifiers `program`
    /// refers to.
    public var customExercises: [UserExercise]
    /// The rows left out: an exercise this version does not know or cannot represent.
    public var droppedExercises: Int
    /// The days left out: a run of a type this version does not know.
    public var droppedDays: Int

    public init(program: Program, customExercises: [UserExercise], droppedExercises: Int, droppedDays: Int) {
        self.program = program
        self.customExercises = customExercises
        self.droppedExercises = droppedExercises
        self.droppedDays = droppedDays
    }
}

/// What reading a link gives (design of 2026-12-26, §5.4).
public enum ReceivedProgramReading: Sendable, Equatable {
    case program(ReceivedProgram)
    /// Written by a later version of Pulse: the app has to be updated to open it.
    case newer
    /// Incomplete or damaged, or without a single day this version can take.
    case unreadable
}
