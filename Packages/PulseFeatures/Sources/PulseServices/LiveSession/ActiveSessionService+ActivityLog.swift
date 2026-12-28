import Foundation
import PulseDomain

extension ActiveSessionService {
    /// Reports an activity logged by hand (docs/analytics.md): only its sport, never its name, date or effort.
    public func reportActivityLogged(_ type: ActivityType) {
        analytics.track(.activityLogged(type: type))
    }
}
