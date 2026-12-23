import Foundation
import PulseDomain
import PulseLocalePin

/// Tests only. The test process is in French, France region (`PulseLocalePin`); `inEnglish` reads the body in English,
/// United States region: catalog strings and formats (`PulseLocale.current`). The body is synchronous: the string
/// language is set for the current thread.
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
