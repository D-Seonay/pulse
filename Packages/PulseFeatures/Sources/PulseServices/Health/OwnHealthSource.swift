import Foundation
import PulseDomain

extension CachedHealthSample {
    /// Vrai si l'échantillon vient de Pulse : l'app iPhone (`ownBundleIdentifier`) ou une de ses extensions, dont l'app montre
    /// (`fr.seonay.pulse.watchkitapp`, spec V2c §5.6 « Lecture »), qui écrit sous son propre identifiant. Une autre app dont
    /// l'identifiant commence pareil (`fr.seonay.pulsex`) n'en est pas. Sans identifiant connu (tests), rien n'est de Pulse.
    func isWritten(byApp ownBundleIdentifier: String?) -> Bool {
        guard let ownBundleIdentifier, let sourceBundleID else { return false }
        return sourceBundleID == ownBundleIdentifier || sourceBundleID.hasPrefix(ownBundleIdentifier + ".")
    }
}
