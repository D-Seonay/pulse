import Foundation
import os

/// Le journal de l'app montre (catégorie « watch »), sous le sous-système de l'app. Comme `PulseLog` côté iPhone, que la montre
/// n'importe pas : le contexte est un texte fixe, l'erreur reste privée, aucune valeur de santé n'y entre.
let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "fr.seonay.pulse.watchkitapp", category: "watch")

extension Logger {
    /// Journalise une erreur rattrapée : domaine et code publics, description privée.
    func failure(_ context: String, _ failure: any Error) {
        let error = failure as NSError
        self.error("""
            \(context, privacy: .public) [\(error.domain, privacy: .public) \(error.code, privacy: .public)] \
            \(String(describing: failure), privacy: .private)
            """)
    }
}
