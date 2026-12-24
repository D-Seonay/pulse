import Foundation

// Lost signal or unavailable position mid-run (issue #206). Outside the body of `RunText`, which hits the length limit
// of SwiftLint.
extension RunText {
    /// The signal lost mid-run: the line on the screen.
    static var signalLost: String {
        String(localized: "Signal GPS perdu : la distance reprend dès qu'il revient.", bundle: .module)
    }

    /// The location stream closed and not restarted: the line on the screen, which does not promise that distance will come back,
    /// and what VoiceOver says once when it appears.
    static var positionUnavailable: String {
        String(localized: "Position indisponible : la course continue au temps.", bundle: .module)
    }

    static func positionAnnouncement(from previous: Bool?, to current: Bool?) -> String? {
        previous == false && current == true ? positionUnavailable : nil
    }

    /// What VoiceOver says when the signal is lost or comes back mid-run, once per change; `nil` without a
    /// change, or when the first state arrives.
    static func signalAnnouncement(from previous: Bool?, to current: Bool?) -> String? {
        guard let previous, let current, previous != current else { return nil }
        return current ? String(localized: "Signal GPS perdu", bundle: .module)
            : String(localized: "Signal GPS retrouvé", bundle: .module)
    }
}
