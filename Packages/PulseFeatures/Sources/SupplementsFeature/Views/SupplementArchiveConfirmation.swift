import PulseDomain
import SwiftUI

extension View {
    /// The « Archiver » confirmation, the same everywhere: the form, the context menu and a row's VoiceOver action.
    /// A non-nil `supplement` presents it; « Archiver » calls `onArchive`, and dismissing resets `supplement` to `nil`.
    func supplementArchiveConfirmation(_ supplement: Binding<Supplement?>,
                                       onArchive: @escaping (Supplement) -> Void) -> some View {
        let isPresented = Binding(get: { supplement.wrappedValue != nil },
                                  set: { if !$0 { supplement.wrappedValue = nil } })
        let title = supplement.wrappedValue.map { String(localized: "Archiver \($0.name) ?", bundle: .module) } ?? ""
        return confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible,
                                  presenting: supplement.wrappedValue) { target in
            Button(String(localized: "Archiver", bundle: .module), role: .destructive) { onArchive(target) }
        } message: { _ in
            Text(String(localized: "Il quitte la liste et ses rappels s'arrêtent. Ses prises restent dans tes données.",
                        bundle: .module))
        }
    }
}
