import Foundation
import PulseDesignSystem
import PulseServices

/// What the « Reprendre la séance » banner shows of a session in progress that is not on screen, at a given moment. Outside
/// a rest: the title, the duration and the progress (« 12 min · 4 séries sur 19 »). During a rest: « Repos », the next set
/// and the time left. The session comes from the in-progress session service; nothing is kept here.
public struct ResumeSessionSummary: Equatable, Sendable {
    public let title: String
    /// The whole minutes elapsed since the start of the session.
    public let elapsedMinutes: Int
    /// The validated and planned work sets, warm-up excluded, like the Live Activity.
    public let doneSets: Int
    public let plannedSets: Int
    /// The rest in progress at the time read; `nil` outside a rest, and as soon as its end has passed.
    public let rest: LiveRest?
    /// The seconds of rest left, rounded up like the displayed timer; 0 outside a rest.
    public let restSecondsLeft: Int
    /// The share of the rest that remains, from 1 to 0; 0 outside a rest.
    public let restFraction: Double
    /// « Développé couché, série 3 »: the exercise and the number of the next set, the one in the session's rest banner,
    /// without its planned values: the accessory line is short.
    public let nextSet: String?
    /// The same, spoken in words.
    let nextSetSpoken: String?

    public init(session: LiveSession, now: Date) {
        title = session.title
        elapsedMinutes = max(0, Int(now.timeIntervalSince(session.startedAt) / 60))
        doneSets = session.doneWorkingSets
        plannedSets = session.plannedWorkingSets
        let rest = session.rest.flatMap { $0.endsAt > now ? $0 : nil }
        self.rest = rest
        restSecondsLeft = rest.map { RestBanner.secondsLeft(of: $0, at: now) } ?? 0
        restFraction = rest.map { RestBanner.remainingFraction(of: $0, at: now) } ?? 0
        nextSet = RestBanner.nextSetTitle(in: session)
        nextSetSpoken = RestBanner.nextSetSpokenText(in: session)
    }

    public var isResting: Bool { rest != nil }

    /// « 4 séries sur 19 », « 1 série sur 19 »; `nil` for a session without a work set.
    public var progressText: String? {
        guard plannedSets > 0 else { return nil }
        return doneSets <= 1
            ? String(localized: "\(doneSets) série sur \(plannedSets)", bundle: .module)
            : String(localized: "\(doneSets) séries sur \(plannedSets)", bundle: .module)
    }

    /// The second line outside a rest: « 12 min · 4 séries sur 19 »; « 12 min » without a work set.
    public var detailText: String {
        let elapsed = PulseFormat.duration(minutes: elapsedMinutes)
        return progressText.map { "\(elapsed) · \($0)" } ?? elapsed
    }

    /// The second line during a rest: « Ensuite : Développé couché, série 3 »; `nil` when everything is validated.
    public var nextSetLine: String? {
        nextSet.map { String(localized: "Ensuite : \($0)", bundle: .module) }
    }

    /// What VoiceOver reads after « Reprendre la séance »: « Push, 12 minutes, 4 séries sur 19 »; during a rest, « Push,
    /// repos, 48 secondes, ensuite Développé couché, série 3 : 70 kilos, 5 répétitions ». The first minute says no duration.
    public var spokenValue: String {
        var parts = [title]
        if isResting {
            parts.append(String(localized: "repos", bundle: .module))
            parts.append(PulseSpoken.duration(seconds: restSecondsLeft))
            if let nextSetSpoken { parts.append(String(localized: "ensuite \(nextSetSpoken)", bundle: .module)) }
        } else {
            if elapsedMinutes > 0 { parts.append(PulseSpoken.duration(seconds: elapsedMinutes * 60)) }
            if let progressText { parts.append(progressText) }
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
