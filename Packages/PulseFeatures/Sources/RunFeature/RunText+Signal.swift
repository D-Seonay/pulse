import Foundation

// Le signal perdu ou la position indisponible en pleine course (issue #206). Hors du corps de `RunText`, qui touche la limite
// de longueur de SwiftLint.
extension RunText {
    /// Le signal perdu en pleine course : la ligne de l'écran.
    static var signalLost: String {
        String(localized: "Signal GPS perdu : la distance reprend dès qu'il revient.", bundle: .module)
    }

    /// Le flux de localisation fermé et non relancé : la ligne de l'écran, qui ne promet pas le retour de la distance, et ce
    /// que VoiceOver dit une fois quand elle apparaît.
    static var positionUnavailable: String {
        String(localized: "Position indisponible : la course continue au temps.", bundle: .module)
    }

    static func positionAnnouncement(from previous: Bool?, to current: Bool?) -> String? {
        previous == false && current == true ? positionUnavailable : nil
    }

    /// Ce que VoiceOver dit quand le signal se perd ou revient en pleine course, une fois par changement ; `nil` sans
    /// changement, ou à l'arrivée du premier état.
    static func signalAnnouncement(from previous: Bool?, to current: Bool?) -> String? {
        guard let previous, let current, previous != current else { return nil }
        return current ? String(localized: "Signal GPS perdu", bundle: .module)
            : String(localized: "Signal GPS retrouvé", bundle: .module)
    }
}
