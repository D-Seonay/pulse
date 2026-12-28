import PulseServices
import SwiftUI

/// « Partager le programme » (design of 2026-12-26, §6): the share sheet of iOS with the link of the active program, its name
/// as the subject and a one-line message. Without a link (a program with no day, or one too large for a link) the row stays,
/// turned off: the note under the section says why, and VoiceOver reads it on the row.
struct ProgramShareRow: View {
    let name: String
    let link: Result<URL, ProgramShareIssue>
    /// The row was tapped, as the share sheet opens.
    let onShare: () -> Void

    var body: some View {
        switch link {
        case .success(let url):
            ShareLink(item: url, subject: Text(name), message: Text(TrainText.shareMessage(programName: name))) { label }
                // A share link has no action of its own to count the tap from.
                .simultaneousGesture(TapGesture().onEnded { onShare() })
                .accessibilityHint(TrainText.shareNote(link))
        case .failure:
            Button {} label: { label }
                .disabled(true)
                .accessibilityHint(TrainText.shareNote(link))
        }
    }

    /// As wide as the row, so that a tap beside the words is counted too.
    private var label: some View {
        Label(String(localized: "Partager le programme", bundle: .module), systemImage: "square.and.arrow.up")
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }
}
