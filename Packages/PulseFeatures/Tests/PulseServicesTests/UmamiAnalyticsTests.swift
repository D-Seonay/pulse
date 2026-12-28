import Foundation
import PulseServices
import Synchronization
import Testing

/// The Umami collect request: address, website, hostname, user agent, and nothing that identifies a person.
struct UmamiAnalyticsTests {
    private let device = AnalyticsDevice(family: "iPhone", osVersion: "26.2", appVersion: "1.0.7", screen: "393x852",
                                         language: "fr-FR")

    private func json(_ request: URLRequest?) throws -> [String: Any] {
        let body = try #require(request?.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    private func payload(_ request: URLRequest?) throws -> [String: Any] {
        try #require(try json(request)["payload"] as? [String: Any])
    }

    @Test func aScreenViewIsAnEventWithoutName() throws {
        let request = UmamiAnalytics.request(for: .todayScreen, screen: nil, configuration: .pulse, device: device)

        #expect(request?.url?.absoluteString == "https://stats.seonay.eu/api/send")
        #expect(request?.httpMethod == "POST")
        #expect(request?.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(try json(request)["type"] as? String == "event")
        let payload = try payload(request)
        #expect(payload["website"] as? String == "e0462c88-9159-46a3-b027-f7e0bc7281d8")
        #expect(payload["hostname"] as? String == "app.pulserecovery.app")
        #expect(payload["url"] as? String == "/today")
        #expect(payload["title"] as? String == "Today")
        #expect(payload["language"] as? String == "fr-FR")
        #expect(payload["screen"] as? String == "393x852")
        #expect(payload["referrer"] as? String == "")
        #expect(payload["name"] == nil)
        #expect(payload["data"] == nil)
    }

    @Test func anEventTakesTheLastScreenAndItsData() throws {
        let event = AnalyticsEvent.workoutCompleted(past: false, exercises: 5, sets: 18)
        let request = UmamiAnalytics.request(for: event, screen: .liveSessionScreen, configuration: .pulse, device: device)

        let payload = try payload(request)
        #expect(payload["name"] as? String == "workout-completed")
        #expect(payload["url"] as? String == "/session/live")
        #expect(payload["title"] as? String == "Live session")
        let data = try #require(payload["data"] as? [String: Any])
        #expect(data["mode"] as? String == "live")
        #expect(data["exercises"] as? String == "4-6")
        #expect(data["sets"] as? String == "10-19")
    }

    @Test func anEventBeforeAnyScreenIsFiledUnderTheRoot() throws {
        let request = UmamiAnalytics.request(for: .appOpen(version: "1.0.7", build: "42"), screen: nil, configuration: .pulse,
                                             device: device)

        let payload = try payload(request)
        #expect(payload["url"] as? String == "/")
        #expect(payload["name"] as? String == "app-open")
        #expect(payload["data"] as? [String: String] == ["version": "1.0.7", "build": "42"])
    }

    /// Only the fields of Umami's collect API: no user, device or install identifier can slip in.
    @Test func thePayloadCarriesNoIdentifier() throws {
        let request = UmamiAnalytics.request(for: .notificationPermission(granted: true), screen: .settingsScreen,
                                             configuration: .pulse, device: device)

        #expect(Set(try json(request).keys) == ["type", "payload"])
        #expect(Set(try payload(request).keys) == ["website", "hostname", "url", "title", "language", "screen", "referrer",
                                                   "name", "data"])
        let headers = Set(request?.allHTTPHeaderFields?.keys.map { $0.lowercased() } ?? [])
        #expect(headers == ["content-type", "user-agent"])
    }

    @Test func theUserAgentLooksLikeSafariOnTheDevice() {
        #expect(device.userAgent == """
            Mozilla/5.0 (iPhone; CPU iPhone OS 26_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Pulse/1.0.7
            """)
        let request = UmamiAnalytics.request(for: .todayScreen, screen: nil, configuration: .pulse, device: device)
        #expect(request?.value(forHTTPHeaderField: "User-Agent") == device.userAgent)

        var iPad = device
        iPad.family = "iPad"
        #expect(iPad.userAgent.hasPrefix("Mozilla/5.0 (iPad; CPU OS 26_2 like Mac OS X) AppleWebKit/605.1.15"))
    }

    @Test func theLanguageIsTheLocaleWithItsRegion() {
        #expect(AnalyticsDevice.language(of: Locale(identifier: "fr_FR")) == "fr-FR")
        #expect(AnalyticsDevice.language(of: Locale(identifier: "en_US")) == "en-US")
        #expect(AnalyticsDevice.language(of: Locale(identifier: "fr")) == "fr")
    }

    // MARK: Opt-out

    @Test func eventsAreSentWhileTheSettingIsOn() {
        let transport = RecordingTransport()
        let analytics = UmamiAnalytics(device: device, preferences: InMemoryAnalyticsPreferencesStore(), transport: transport)

        analytics.track(.todayScreen)
        analytics.track(.recoveryScoreViewed)

        #expect(transport.requests.count == 2)
    }

    @Test func turningTheSettingOffStopsSendingAtOnce() throws {
        let transport = RecordingTransport()
        let preferences = InMemoryAnalyticsPreferencesStore()
        let analytics = UmamiAnalytics(device: device, preferences: preferences, transport: transport)

        analytics.track(.todayScreen)
        preferences.setEnabled(false)
        analytics.track(.statsScreen)
        analytics.track(.checkInCompleted)
        #expect(transport.requests.count == 1)

        // Back on, the next event is filed under the screen viewed while it was off.
        preferences.setEnabled(true)
        analytics.track(.checkInCompleted)
        #expect(transport.requests.count == 2)
        #expect(try payload(transport.requests.last)["url"] as? String == "/stats")
    }

    @Test func theScreenSizeKnownLaterIsSentFromThen() throws {
        let transport = RecordingTransport()
        let analytics = UmamiAnalytics(device: device, preferences: InMemoryAnalyticsPreferencesStore(), transport: transport)
        analytics.setScreen("1024x1366")
        analytics.track(.todayScreen)
        #expect(try payload(transport.requests.last)["screen"] as? String == "1024x1366")
    }

    @Test func theNoOpTrackerSendsNothing() {
        let tracker: any AnalyticsTracking = NoAnalytics()
        tracker.track(.todayScreen)
        tracker.track(.checkInCompleted)
        // Nothing to observe: the point is that it compiles to nothing and never touches the network.
    }

    @Test func theRecordingTrackerKeepsScreensAndNames() {
        let analytics = RecordingAnalytics()
        analytics.track(.todayScreen)
        analytics.track(.checkInCompleted)

        #expect(analytics.screens == ["/today"])
        #expect(analytics.names == ["check-in-completed"])
    }
}

/// The opt-out setting: on by default, kept per suite.
@Suite(.serialized)
struct AnalyticsPreferencesTests {
    private let suite = "fr.seonay.pulse.tests.analytics"

    private func clearSuite() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    @Test func statisticsAreOnByDefaultAndTheChoiceIsKept() {
        clearSuite()
        defer { clearSuite() }
        let store = UserDefaultsAnalyticsPreferencesStore(suiteName: suite)
        #expect(store.isEnabled)

        store.setEnabled(false)
        #expect(!UserDefaultsAnalyticsPreferencesStore(suiteName: suite).isEnabled)
        #expect(UserDefaults(suiteName: suite)?.object(forKey: "pulse.analytics.enabled") as? Bool == false)
    }

    @Test func theInMemoryStoreRoundTrips() {
        let store = InMemoryAnalyticsPreferencesStore()
        #expect(store.isEnabled)
        store.setEnabled(false)
        #expect(!store.isEnabled)
    }
}

/// Each widget or control is reported once per device, and only while statistics are on.
@Suite(.serialized)
struct WidgetInstallReporterTests {
    private let suite = "fr.seonay.pulse.tests.analytics-widgets"
    private let recovery = WidgetInstallReporter.Installed(kind: "fr.seonay.pulse.Recovery", family: "systemSmall")
    private let control = WidgetInstallReporter.Installed(kind: "fr.seonay.pulse.LaunchSessionControl", family: "control")

    private func clearSuite() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    @Test func eachWidgetIsReportedOnce() {
        clearSuite()
        defer { clearSuite() }
        let analytics = RecordingAnalytics()
        let reporter = WidgetInstallReporter(analytics: analytics, preferences: InMemoryAnalyticsPreferencesStore(),
                                             suiteName: suite)
        reporter.report([recovery, control, recovery])
        reporter.report([recovery, control])

        #expect(analytics.events == [.widgetInstalled(kind: control.kind, family: "control"),
                                     .widgetInstalled(kind: recovery.kind, family: "systemSmall")])
    }

    @Test func nothingIsReportedOrRememberedWhileStatisticsAreOff() {
        clearSuite()
        defer { clearSuite() }
        let analytics = RecordingAnalytics()
        let preferences = InMemoryAnalyticsPreferencesStore(isEnabled: false)
        let reporter = WidgetInstallReporter(analytics: analytics, preferences: preferences, suiteName: suite)
        reporter.report([recovery])
        #expect(analytics.events.isEmpty)

        preferences.setEnabled(true)
        reporter.report([recovery])
        #expect(analytics.names == ["widget-installed"])
    }
}

/// Counts leave the iPhone as buckets only.
struct AnalyticsBucketTests {
    @Test(arguments: [(0, "0"), (1, "1-3"), (3, "1-3"), (4, "4-6"), (9, "7-9"), (10, "10+"), (42, "10+")])
    func exercises(count: Int, bucket: String) {
        #expect(AnalyticsBucket.exercises(count) == bucket)
    }

    @Test(arguments: [(0, "0"), (1, "1-9"), (19, "10-19"), (25, "20-29"), (30, "30+")])
    func sets(count: Int, bucket: String) {
        #expect(AnalyticsBucket.sets(count) == bucket)
    }

    @Test(arguments: [(0, "0"), (1, "1"), (2, "2-9"), (49, "10-49"), (500, "50+")])
    func sessions(count: Int, bucket: String) {
        #expect(AnalyticsBucket.sessions(count) == bucket)
    }

    /// Every event name is kebab-case, so that reports can be filtered and the list in docs/analytics.md matches.
    @Test func eventNamesAreKebabCase() {
        let events: [AnalyticsEvent] = [
            .appOpen(version: "1", build: "1"), .widgetInstalled(kind: "k", family: "f"), .onboardingStarted,
            .onboardingStep("health"), .onboardingCompleted(customProgram: false, morningNotification: true), .onboardingRestored,
            .healthPermission(.requested, source: .onboarding), .notificationPermission(granted: false), .recoveryScoreViewed,
            .checkInCompleted, .workoutStarted(past: false, fromProgram: true), .workoutCompleted(past: true, exercises: 1, sets: 1),
            .workoutAbandoned(past: false), .runStarted(type: "easy"), .runCompleted, .hevyImportCompleted(sessions: 3),
            .programShared, .programLinkOpened(.ok), .programImported(activated: true)
        ]
        for name in events.compactMap(\.name) {
            #expect(name.range(of: "^[a-z]+(-[a-z]+)*$", options: .regularExpression) != nil, "\(name)")
        }
        #expect(events.allSatisfy { !$0.isScreenView })
    }
}

private final class RecordingTransport: AnalyticsTransport {
    private let sent = Mutex<[URLRequest]>([])

    var requests: [URLRequest] {
        sent.withLock { $0 }
    }

    func send(_ request: URLRequest) {
        sent.withLock { $0.append(request) }
    }
}
