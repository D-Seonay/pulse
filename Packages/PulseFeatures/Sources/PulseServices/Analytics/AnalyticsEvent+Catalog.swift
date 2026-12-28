import Foundation
import PulseDomain

/// Every screen and event the app sends, in one place. Keep docs/analytics.md in step with this file: a name, once shipped,
/// never changes meaning.
public extension AnalyticsEvent {
    // MARK: Screens

    /// A screen view. `path` is kebab-case under a tab ("/today/why"); `title` is English.
    static func screen(_ path: String, title: String) -> AnalyticsEvent {
        AnalyticsEvent(name: nil, path: path, title: title)
    }

    static let todayScreen = screen("/today", title: "Today")
    static let whyScreen = screen("/today/why", title: "Why")
    static let planningScreen = screen("/planning", title: "Planning")
    static let sessionScreen = screen("/session", title: "Session")
    static let liveSessionScreen = screen("/session/live", title: "Live session")
    static let statsScreen = screen("/stats", title: "Stats")
    static let profileScreen = screen("/profile", title: "Profile")
    static let settingsScreen = screen("/profile/settings", title: "Settings")
    static let runScreen = screen("/run", title: "Run")
    static let mixedScreen = screen("/mixed", title: "Mixed day")
    static let weekReviewScreen = screen("/week-review", title: "Week review")

    /// "/profile/settings/notifications".
    static func settingsPageScreen(_ page: String) -> AnalyticsEvent {
        screen("/profile/settings/\(page)", title: "Settings: \(page)")
    }

    /// "/onboarding/health".
    static func onboardingScreen(_ step: String) -> AnalyticsEvent {
        screen("/onboarding/\(step)", title: "Onboarding: \(step)")
    }

    // MARK: App

    /// The app came to the foreground. `version` and `build` come from the Info.plist.
    static func appOpen(version: String, build: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "app-open", data: ["version": .string(version), "build": .string(build)])
    }

    /// A widget or control seen for the first time on this device: its kind ("fr.seonay.pulse.Recovery") and family
    /// ("systemSmall", "accessoryCircular", "control").
    static func widgetInstalled(kind: String, family: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "widget-installed", data: ["kind": .string(kind), "family": .string(family)])
    }

    // MARK: Onboarding

    static let onboardingStarted = AnalyticsEvent(name: "onboarding-started")

    /// A step reached going forward ("health", "profile", "goals", "constraints", "program", "calibration").
    static func onboardingStep(_ step: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "onboarding-step", data: ["step": .string(step)])
    }

    /// `customProgram`: "I build my own" rather than a template; `morningNotification`: the morning score notification is on.
    static func onboardingCompleted(customProgram: Bool, morningNotification: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "onboarding-completed",
                       data: ["program": .string(customProgram ? "custom" : "template"),
                              "morning_notification": .bool(morningNotification)])
    }

    /// A finished profile arrived from iCloud: the onboarding is skipped.
    static let onboardingRestored = AnalyticsEvent(name: "onboarding-restored")

    // MARK: Permissions

    /// Where the Apple Health request was made: the onboarding step, or later ("Connect Apple Health" in Settings, on the
    /// check-in banner or on the fitness age card).
    enum HealthPermissionSource: String, Sendable {
        case onboarding
        case afterOnboarding = "after-onboarding"
    }

    /// What became of the Apple Health request. HealthKit never says whether reading was granted: "requested" only means the
    /// system sheet was answered.
    enum HealthPermissionResult: String, Sendable {
        case requested
        case failed
        case skipped
    }

    static func healthPermission(_ result: HealthPermissionResult, source: HealthPermissionSource) -> AnalyticsEvent {
        AnalyticsEvent(name: "health-permission", data: ["result": .string(result.rawValue), "source": .string(source.rawValue)])
    }

    /// The answer iOS gave to a notification authorization request.
    static func notificationPermission(granted: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "notification-permission", data: ["granted": .bool(granted)])
    }

    // MARK: Recovery

    /// The day's score was shown on Today (once a day per launch); the score itself is never sent.
    static let recoveryScoreViewed = AnalyticsEvent(name: "recovery-score-viewed")
    static let checkInCompleted = AnalyticsEvent(name: "check-in-completed")

    // MARK: Training

    /// "live" for a session done now, "past" for one entered afterwards.
    static func workoutStarted(past: Bool, fromProgram: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "workout-started",
                       data: ["mode": .string(past ? "past" : "live"), "type": .string(fromProgram ? "program" : "free")])
    }

    static func workoutCompleted(past: Bool, exercises: Int, sets: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "workout-completed",
                       data: ["mode": .string(past ? "past" : "live"), "exercises": .string(AnalyticsBucket.exercises(exercises)),
                              "sets": .string(AnalyticsBucket.sets(sets))])
    }

    static func workoutAbandoned(past: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "workout-abandoned", data: ["mode": .string(past ? "past" : "live")])
    }

    /// `type`: "easy", "intervals", "long", or "free" outside a plan.
    static func runStarted(type: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "run-started", data: ["type": .string(type)])
    }

    static let runCompleted = AnalyticsEvent(name: "run-completed")

    /// `type`: the sport's raw value ("pilates", "golf"...), never the name typed for « Autre activité ».
    static func activityLogged(type: ActivityType) -> AnalyticsEvent {
        AnalyticsEvent(name: "activity-logged", data: ["type": .string(type.rawValue)])
    }

    /// A mixed day (Hyrox style) starts; `steps` is the bucket of steps over every round.
    static func mixedSessionStarted(steps: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "mixed-session-started", data: ["steps": .string(AnalyticsBucket.sets(steps))])
    }

    /// How a saved mixed day ended: every step done, or stopped (« Arrêter » or an interrupted session) with the steps done.
    enum MixedSessionResult: String, Sendable {
        case completed
        case stopped
    }

    /// A mixed day is saved; `steps` is the bucket of steps done.
    static func mixedSessionFinished(_ result: MixedSessionResult, steps: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "mixed-session-finished",
                       data: ["result": .string(result.rawValue), "steps": .string(AnalyticsBucket.sets(steps))])
    }

    static func hevyImportCompleted(sessions: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "hevy-import-completed", data: ["sessions": .string(AnalyticsBucket.sessions(sessions))])
    }

    // MARK: Shared programs

    /// « Partager le programme » was tapped. Nothing of the program is sent: no name, no count.
    static let programShared = AnalyticsEvent(name: "program-shared")

    /// What the app made of the link of a shared program: read, incomplete or damaged ("invalid"), or written by a later
    /// version of Pulse.
    enum ProgramLinkResult: String, Sendable {
        case ok
        case invalid
        case newer
    }

    /// The app read the link of a shared program. The link itself is never sent.
    static func programLinkOpened(_ result: ProgramLinkResult) -> AnalyticsEvent {
        AnalyticsEvent(name: "program-link-opened", data: ["result": .string(result.rawValue)])
    }

    /// A program received by link was saved; `activated`: as the active program.
    static func programImported(activated: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "program-imported", data: ["activated": .bool(activated)])
    }
}
