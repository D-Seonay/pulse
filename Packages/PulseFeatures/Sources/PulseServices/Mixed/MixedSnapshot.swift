import Foundation
import PulseDomain

/// The mixed day in progress, as the running screen shows it.
public struct MixedSnapshot: Sendable, Equatable {
    public var draft: MixedDraft
    public var progress: MixedProgress
    /// True for `MixedSessionService.undoWindow` seconds after the last « Étape suivante ».
    public var canUndo: Bool

    public init(draft: MixedDraft, progress: MixedProgress, canUndo: Bool) {
        self.draft = draft
        self.progress = progress
        self.canUndo = canUndo
    }
}

/// A gesture from the Live Activity or the lock screen.
public enum MixedControl: Sendable {
    case advance
    case pause
    case resume
}
