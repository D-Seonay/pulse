import Foundation

/// What a start of location tracking does to the background session (`CLBackgroundActivitySession`) that keeps the run going with
/// the screen locked (#279). Per CoreLocation, a new session only becomes active in the foreground, with the app in direct use; an
/// active session keeps running in the background, and once closed it never comes back. A GPS restart in the middle of a run, often
/// with the screen locked, therefore keeps the session that holds the run: it only restarts the location updates. Creating another
/// one there would not activate it, and closing the old one would let iOS suspend the app.
public enum RunBackgroundSessionStep: Sendable, Equatable {
    /// Keep the session that is already open: a restart during the run.
    case keep
    /// Open one: the start of the run, in the foreground, or its resumption at app launch.
    case create
    /// Close the one that remains: tracking must no longer continue in the background (start preview).
    case end
    /// No session and no need for one.
    case none

    public static func onStart(hasSession: Bool, keepsRunningInBackground: Bool) -> Self {
        switch (keepsRunningInBackground, hasSession) {
        case (true, true): .keep
        case (true, false): .create
        case (false, true): .end
        case (false, false): .none
        }
    }
}
