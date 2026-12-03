import PulseDesignSystem
import SwiftUI

/// Confirmation de la suppression totale (spec M2 §7.1). Un échec garde la feuille ouverte avec son message ; elle ne se ferme
/// (et `onErased` ne part) qu'une fois tout supprimé.
struct EraseConfirmationView: View {
    static var confirmationWord: String {
        String(localized: "SUPPRIMER", comment: "Mot à taper, en capitales, pour confirmer l'effacement de toutes les données")
    }

    let model: DataDebugModel
    /// Appelé après une suppression réussie, une fois la feuille fermée.
    let onErased: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var includeAppleHealth = false
    @State private var typed = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(String(localized: "Toutes les données de Pulse seront effacées sur cet iPhone et dans iCloud."))
                    Text(String(localized: "Cela comprend les photos de séance, iCloud compris, et les photos de corps de cet iPhone."))
                    Text(String(localized: "La suppression dans iCloud se termine dès que l'iPhone est en ligne."))
                }
                Section {
                    Toggle(String(localized: "Supprimer aussi ce que Pulse a écrit dans Apple Santé"), isOn: $includeAppleHealth)
                    Text(String(localized: """
                    Les entraînements de musculation que Pulse y a enregistrés depuis cet iPhone, et leur énergie.
                    """))
                        .font(.footnote).foregroundStyle(.secondary)
                    // L'iPhone ne peut pas supprimer ce que l'app montre a écrit (spec V2c §12 a) : la demande lui part en file.
                    Text(String(localized: """
                    Ceux que l'Apple Watch a enregistrés : la demande part vers la montre, qui les supprime dès qu'elle la reçoit, \
                    même plus tard si elle est hors de portée. Sans l'app Pulse sur la montre, ou si son accès à Santé a été \
                    retiré, supprimez-les dans l'app Santé.
                    """))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    TextField(String(localized: "Tapez \(Self.confirmationWord) pour confirmer"), text: $typed)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    if model.isBusy {
                        HStack { ProgressView(); Text(String(localized: "Suppression en cours…")) }
                    } else {
                        Button(String(localized: "Supprimer définitivement"), role: .destructive) {
                            Task {
                                await model.erase(includeAppleHealth: includeAppleHealth)
                                guard model.didErase else { return }
                                dismiss()
                                await onErased()
                            }
                        }
                        .disabled(typed != Self.confirmationWord)
                    }
                    if let error = model.lastError, !model.isBusy {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.bad)
                    }
                }
            }
            .navigationTitle(String(localized: "Tout supprimer"))
            .toolbar { Button(String(localized: "Annuler")) { dismiss() }.disabled(model.isBusy) }
        }
        .interactiveDismissDisabled(model.isBusy)
    }
}
