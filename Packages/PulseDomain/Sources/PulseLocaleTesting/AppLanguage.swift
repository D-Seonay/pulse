import Foundation
import PulseDomain
import PulseLocalePin

/// Tests seulement. Le processus de test est en français, région France (`PulseLocalePin`) ; `inEnglish` lit le corps en anglais,
/// région États-Unis : chaînes des catalogues et formats (`PulseLocale.current`). Le corps est synchrone : la langue des chaînes
/// est posée pour le fil courant.
public enum AppLanguage {
    public static let english = Locale(identifier: "en_US")
    public static let british = Locale(identifier: "en_GB")
    public static let french = Locale(identifier: "fr_FR")

    public static func inEnglish<T>(_ locale: Locale = english, _ body: () throws -> T) rethrows -> T {
        PulseLocalePinSetThreadLanguage("en")
        defer { PulseLocalePinSetThreadLanguage(nil) }
        return try PulseLocale.$scoped.withValue(locale) { try body() }
    }
}
