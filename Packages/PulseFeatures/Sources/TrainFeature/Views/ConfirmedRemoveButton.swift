import PulseDesignSystem
import SwiftUI

/// A « Retirer … » button that asks for confirmation first (issue #330): « Retirer le bloc », « Retirer l'objectif ». The
/// dialog repeats the action as its title, and its message says what disappears and that it cannot be undone. The label is
/// drawn in the palette signal rather than the system red, too light on paper (3.4:1), like « Archiver » of a supplement.
struct ConfirmedRemoveButton: View {
    private let title: String
    private let question: String
    private let message: String
    private let action: () -> Void
    /// The message of the open confirmation, frozen at the tap; `nil` when nothing is pending.
    @State private var pending: String?

    /// `title` is for the button and for the confirmation's, `question` for the dialog title. `action` runs on confirmation.
    init(_ title: String, question: String, message: String, action: @escaping () -> Void) {
        self.title = title
        self.question = question
        self.message = message
        self.action = action
    }

    var body: some View {
        Button(role: .destructive) {
            pending = message
        } label: {
            Text(title)
                .foregroundStyle(PulsePalette.bad)
        }
        .confirmationDialog(question, isPresented: isConfirming, titleVisibility: .visible, presenting: pending) { _ in
            Button(title, role: .destructive, action: action)
        } message: { text in
            Text(text)
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
    }
}
