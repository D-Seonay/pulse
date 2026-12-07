import Foundation
import PulseDesignSystem
import PulseServices

/// Ce que le bandeau « Reprendre la séance » montre d'une séance en cours qui n'est pas à l'écran, à un instant donné. Hors
/// repos : le titre, la durée et l'avancement (« 12 min · 4 séries sur 19 »). Pendant un repos : « Repos », la série suivante et
/// le temps restant. La séance vient du service de la séance en cours ; rien n'est gardé ici.
public struct ResumeSessionSummary: Equatable, Sendable {
    public let title: String
    /// Les minutes entières écoulées depuis le début de la séance.
    public let elapsedMinutes: Int
    /// Les séries de travail validées et prévues, échauffement exclu, comme la Live Activity.
    public let doneSets: Int
    public let plannedSets: Int
    /// Le repos en cours à l'instant lu ; `nil` hors repos, et dès que sa fin est passée.
    public let rest: LiveRest?
    /// Les secondes de repos qui restent, arrondies au-dessus comme le chrono affiché ; 0 hors repos.
    public let restSecondsLeft: Int
    /// La part du repos qui reste, de 1 à 0 ; 0 hors repos.
    public let restFraction: Double
    /// « Développé couché, série 3 » : l'exercice et le rang de la série suivante, celle du bandeau de repos de la séance, sans
    /// ses valeurs prévues : la ligne de l'accessoire est courte.
    public let nextSet: String?
    /// La même, dite en mots.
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

    /// « 4 séries sur 19 », « 1 série sur 19 » ; `nil` pour une séance sans série de travail.
    public var progressText: String? {
        guard plannedSets > 0 else { return nil }
        return doneSets <= 1
            ? String(localized: "\(doneSets) série sur \(plannedSets)", bundle: .module)
            : String(localized: "\(doneSets) séries sur \(plannedSets)", bundle: .module)
    }

    /// La seconde ligne hors repos : « 12 min · 4 séries sur 19 » ; « 12 min » sans série de travail.
    public var detailText: String {
        let elapsed = PulseFormat.duration(minutes: elapsedMinutes)
        return progressText.map { "\(elapsed) · \($0)" } ?? elapsed
    }

    /// La seconde ligne pendant un repos : « Ensuite : Développé couché, série 3 » ; `nil` quand tout est validé.
    public var nextSetLine: String? {
        nextSet.map { String(localized: "Ensuite : \($0)", bundle: .module) }
    }

    /// Ce que VoiceOver lit après « Reprendre la séance » : « Push, 12 minutes, 4 séries sur 19 » ; pendant un repos, « Push,
    /// repos, 48 secondes, ensuite Développé couché, série 3 : 70 kilos, 5 répétitions ». La première minute ne dit pas de durée.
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
