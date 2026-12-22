import Foundation
import Synchronization

/// Where and as what the app reports: the publisher's self-hosted Umami (https://stats.seonay.eu), website "Pulse iOS".
public struct UmamiConfiguration: Sendable, Equatable {
    public var endpoint: URL
    public var websiteID: String
    /// The hostname reports are filed under; the app has no web address of its own.
    public var hostname: String

    public init(endpoint: URL, websiteID: String, hostname: String) {
        self.endpoint = endpoint
        self.websiteID = websiteID
        self.hostname = hostname
    }

    public static let pulse = UmamiConfiguration(endpoint: URL(string: "https://stats.seonay.eu/api/send")!,
                                                 websiteID: "e0462c88-9159-46a3-b027-f7e0bc7281d8",
                                                 hostname: "app.pulserecovery.app")
}

/// What Umami derives the browser, OS, device and language columns from. Nothing here identifies a device: the model family
/// only ("iPhone", "iPad"), the iOS version, the screen size in points and the app's language.
public struct AnalyticsDevice: Sendable, Equatable {
    /// "iPhone" or "iPad".
    public var family: String
    /// "26.2".
    public var osVersion: String
    /// "1.0.7".
    public var appVersion: String
    /// "393x852", in points.
    public var screen: String
    /// "fr-FR".
    public var language: String

    public init(family: String, osVersion: String, appVersion: String, screen: String, language: String) {
        self.family = family
        self.osVersion = osVersion
        self.appVersion = appVersion
        self.screen = screen
        self.language = language
    }

    /// A Safari-like user agent: Umami ignores requests whose user agent looks like a bot, and reads the OS and the device
    /// from it. "Mozilla/5.0 (iPhone; CPU iPhone OS 26_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148
    /// Pulse/1.0.7".
    public var userAgent: String {
        let os = osVersion.replacingOccurrences(of: ".", with: "_")
        let platform = family == "iPad" ? "iPad; CPU OS \(os)" : "iPhone; CPU iPhone OS \(os)"
        return "Mozilla/5.0 (\(platform) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Pulse/\(appVersion)"
    }

    /// "fr-FR" from a locale; "fr" when the locale has no region.
    public static func language(of locale: Locale) -> String {
        let code = locale.language.languageCode?.identifier ?? "en"
        guard let region = locale.region?.identifier else { return code }
        return "\(code)-\(region)"
    }
}

/// Sends a request and forgets it: no answer is awaited, no error reported, nothing retried.
public protocol AnalyticsTransport: Sendable {
    func send(_ request: URLRequest)
}

/// An ephemeral session: no cookie, no cache, no credential, a short timeout, and no waiting for a connection. Offline, the
/// event is simply lost.
public final class URLSessionAnalyticsTransport: AnalyticsTransport {
    private let session: URLSession

    public init(timeout: TimeInterval = 10) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) {
        session.dataTask(with: request) { _, _, _ in }.resume()
    }
}

/// The live tracker: one POST to Umami's collect API per event, while the setting is on. Events without a path take the last
/// screen viewed, as Umami attributes an event to a page.
public final class UmamiAnalytics: AnalyticsTracking {
    private struct State {
        var device: AnalyticsDevice
        /// The last screen viewed, which the next events are filed under.
        var screen: AnalyticsEvent?
    }

    private let configuration: UmamiConfiguration
    private let preferences: any AnalyticsPreferencesStore
    private let transport: any AnalyticsTransport
    private let state: Mutex<State>

    public init(configuration: UmamiConfiguration = .pulse, device: AnalyticsDevice, preferences: any AnalyticsPreferencesStore,
                transport: any AnalyticsTransport = URLSessionAnalyticsTransport()) {
        self.configuration = configuration
        self.preferences = preferences
        self.transport = transport
        state = Mutex(State(device: device))
    }

    public func track(_ event: AnalyticsEvent) {
        let (device, screen) = state.withLock { state in
            if event.isScreenView { state.screen = event }
            return (state.device, state.screen)
        }
        guard preferences.isEnabled,
              let request = Self.request(for: event, screen: screen, configuration: configuration, device: device) else { return }
        transport.send(request)
    }

    public func setScreen(_ screen: String) {
        state.withLock { $0.device.screen = screen }
    }

    /// The collect request of an event: `screen` is the screen it happened on ("/" before any). `nil` if it cannot be encoded.
    public static func request(for event: AnalyticsEvent, screen: AnalyticsEvent?, configuration: UmamiConfiguration,
                               device: AnalyticsDevice) -> URLRequest? {
        let body = Body(payload: Payload(
            website: configuration.websiteID, hostname: configuration.hostname, url: event.path ?? screen?.path ?? "/",
            title: event.title ?? screen?.title ?? "", language: device.language, screen: device.screen, referrer: "",
            name: event.name, data: event.data.isEmpty ? nil : event.data))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let json = try? encoder.encode(body) else { return nil }
        var request = URLRequest(url: configuration.endpoint)
        request.httpMethod = "POST"
        request.httpBody = json
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(device.userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    struct Body: Encodable {
        var type = "event"
        var payload: Payload
    }

    /// Umami's payload. `name` and `data` are left out of a screen view.
    struct Payload: Encodable {
        var website: String
        var hostname: String
        var url: String
        var title: String
        var language: String
        var screen: String
        var referrer: String
        var name: String?
        var data: [String: AnalyticsValue]?
    }
}
