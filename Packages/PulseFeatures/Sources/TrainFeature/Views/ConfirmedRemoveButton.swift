import PulseDesignSystem
import SwiftUI

/// Un bouton « Retirer … » qui demande d'abord confirmation (issue #330) : « Retirer le bloc », « Retirer l'objectif ». La
/// boîte redit l'action en titre, et son message dit ce qui disparaît et que ça ne se défait pas. Le libellé s'écrit dans le
/// signal de la palette plutôt que dans le rouge système, trop clair sur le papier (3,4:1), comme « Archiver » d'un complément.
struct ConfirmedRemoveButton: View {
    private let title: String
    private let question: String
    private let message: String
    private let action: () -> Void
    /// Le message de la confirmation ouverte, figé au toucher ; `nil` sans demande.
    @State private var pending: String?

    /// `title` sert au bouton et à celui de la confirmation, `question` au titre de la boîte. `action` part à la confirmation.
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
