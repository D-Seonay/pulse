import Foundation
import PulseDomain

extension WidgetSnapshot {
    /// The day's snapshot: rounded score, category, title, detail and lightening of the session, nothing else.
    public init(recovery: DailyRecovery, session: TodaySession) {
        self.init(day: recovery.day, score: Int(recovery.score.rounded()), category: recovery.category,
                  isEstimated: recovery.isEstimated, sessionTitle: session.title, isLightened: session.isLightened,
                  sessionDetail: session.activeDay.flatMap(WidgetPlanning.detail(of:)))
    }
}

extension RecoveryCategory {
    /// The category in mid-sentence, in lowercase.
    public var sentenceName: String {
        switch self {
        case .optimal: String(localized: "forme optimale", bundle: .module)
        case .normal: String(localized: "forme normale", bundle: .module)
        case .moderateFatigue: String(localized: "fatigue modérée", bundle: .module)
        case .overreached: String(localized: "surmenage", bundle: .module)
        }
    }
}
