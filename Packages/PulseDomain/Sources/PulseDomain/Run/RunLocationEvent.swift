import Foundation

/// What location tracking delivers: a point, or what the system says when it gives none (issue #206).
public enum RunLocationEvent: Sendable, Equatable {
    case point(RunTrackPoint)
    /// The device is not moving: the system suspends its points (red light, standing break, treadmill). The signal is not lost, the
    /// points resume at the first movement.
    case stationary
    /// The system cannot give a position: out of range, permission removed or restricted.
    case unavailable
}
