import Foundation

/// The addresses that carry a shared program (design §5.1). The program itself is the fragment, what follows `#`:
/// it never reaches a server.
///
/// | Address | Use |
/// | :--- | :--- |
/// | `https://pulserecovery.app/p#v1.<data>` | What the app shares when it runs in French. |
/// | `https://pulserecovery.app/en/p#v1.<data>` | What the app shares in any other language. |
/// | `fr.seonay.pulse://program#v1.<data>` | The « J'ai déjà Pulse » button of the page. Never shared by the app. |
public enum SharedProgramAddress {
    /// The domain of the site, which the app is associated with (`applinks:` in its entitlements).
    public static let host = "pulserecovery.app"
    /// The host of the link on the scheme of the app: `fr.seonay.pulse://program`. It is not an `AppLink`: it opens no
    /// screen by itself, it carries a program.
    public static let appLinkName = "program"

    private static let frenchPath = "/p"
    private static let englishPath = "/en/p"

    /// The address to share for `fragment` (`v1.<data>`): the page in French, or the English page.
    public static func webAddress(fragment: String, french: Bool) -> String {
        "https://\(host)\(french ? frenchPath : englishPath)#\(fragment)"
    }

    /// What follows `#` when `url` is a program link in one of its three forms, as the address writes it (nothing is
    /// percent-decoded: the limit of a link is on what is written). Empty when the address has no fragment. Nil when
    /// `url` is not a program link.
    public static func fragment(of url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false), isProgramLink(components) else { return nil }
        return components.percentEncodedFragment ?? ""
    }

    private static func isProgramLink(_ components: URLComponents) -> Bool {
        let host = components.host?.lowercased()
        // A slash at the end of the path is the same page.
        let path = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        switch components.scheme?.lowercased() {
        case "https": return host == Self.host && [frenchPath, englishPath].contains(path)
        case AppLink.scheme: return host == appLinkName && path.isEmpty
        default: return false
        }
    }
}
