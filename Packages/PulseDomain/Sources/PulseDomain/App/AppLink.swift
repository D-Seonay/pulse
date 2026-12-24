import Foundation

/// The links the app can open: `fr.seonay.pulse://today` leads to Today, `fr.seonay.pulse://supplements` to the Supplements
/// screen, `fr.seonay.pulse://planning` to the Planning tab, `fr.seonay.pulse://start-session` starts (or reopens) today's
/// session from Today, `fr.seonay.pulse://why` pushes the « Pourquoi » screen of today's score,
/// `fr.seonay.pulse://run` opens the start of today's run (or the run in progress), `fr.seonay.pulse://body-photos`
/// opens the body photos (behind Face ID) from Profile, `fr.seonay.pulse://night` opens the Night screen, and
/// `fr.seonay.pulse://week-review` the recap of the week that is ending.
public enum AppLink: String, Sendable {
    case today
    case supplements
    case planning
    case startSession = "start-session"
    case why
    case run
    case bodyPhotos = "body-photos"
    case night
    case weekReview = "week-review"

    public static let scheme = "fr.seonay.pulse"

    public var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = rawValue
        return components.url
    }

    public init?(url: URL) {
        guard url.scheme == Self.scheme, let host = url.host, let link = AppLink(rawValue: host) else { return nil }
        self = link
    }
}
