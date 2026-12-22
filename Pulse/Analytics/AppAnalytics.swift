import Foundation
import PulseServices
import UIKit
import WidgetKit

/// Anonymous usage statistics of the app (docs/analytics.md): sent to the publisher's self-hosted Umami in Release builds only.
/// Debug builds, and with them the unit tests, the UI tests and the previews, never send anything; the widget extension has no
/// tracker at all.
enum AppAnalytics {
    /// The statistics setting and the widgets already reported live in a suite of their own, next to the app's: erasing all data
    /// empties the app's suite, and must not turn statistics back on for someone who turned them off.
    static func suiteName(defaultsSuite: String?) -> String {
        "\(defaultsSuite ?? Bundle.main.bundleIdentifier ?? "fr.seonay.pulse").analytics"
    }

    /// The app's tracker: Umami in Release, reading the setting of the app's own suite; nothing in Debug.
    static func liveTracker() -> any AnalyticsTracking {
        #if DEBUG
        NoAnalytics()
        #else
        UmamiAnalytics(device: device(),
                       preferences: UserDefaultsAnalyticsPreferencesStore(suiteName: suiteName(defaultsSuite: nil)))
        #endif
    }

    /// The model family, the iOS version, the app version and the app's language. The screen size is a typical one until the
    /// first window gives the real one (`AppDependencies.reportAppOpen()`).
    static func device() -> AnalyticsDevice {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let family = modelIdentifier.hasPrefix("iPad") ? "iPad" : "iPhone"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return AnalyticsDevice(family: family, osVersion: "\(os.majorVersion).\(os.minorVersion)", appVersion: version,
                               screen: family == "iPad" ? "820x1180" : "393x852", language: language)
    }

    /// The language the app is shown in ("fr" or "en"), with the iPhone's region: "fr-FR", "en-US".
    private static var language: String {
        let code = Bundle.main.preferredLocalizations.first ?? "fr"
        let identifier = Locale.current.region.map { "\(code)_\($0.identifier)" } ?? code
        return AnalyticsDevice.language(of: Locale(identifier: identifier))
    }

    /// "iPhone17,3"; on the simulator, the simulated model. Only its family is sent.
    private static var modelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { bytes in
            String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8) ?? ""
        }
    }

    /// The widgets on the Home and Lock Screens, and the controls in Control Center, by kind and family.
    static func installedWidgets() async -> [WidgetInstallReporter.Installed] {
        let widgets = (try? await WidgetCenter.shared.currentConfigurations()) ?? []
        let controls = (try? await ControlCenter.shared.currentControls()) ?? []
        return widgets.map { WidgetInstallReporter.Installed(kind: $0.kind, family: String(describing: $0.family)) }
            + controls.map { WidgetInstallReporter.Installed(kind: $0.kind, family: "control") }
    }
}

/// The statistics of the app, assembled once: the tracker of the wiring, the setting and the widgets already reported, both in
/// the statistics suite next to the wiring's preferences.
struct AnalyticsDependencies: Sendable {
    let tracker: any AnalyticsTracking
    /// "Share anonymous usage statistics".
    let preferences: any AnalyticsPreferencesStore
    /// The widgets and controls reported once each, at app open.
    let widgetInstalls: WidgetInstallReporter

    init(_ wiring: AppDependencies.Wiring) {
        let suite = AppAnalytics.suiteName(defaultsSuite: wiring.defaultsSuite)
        tracker = wiring.analytics
        preferences = UserDefaultsAnalyticsPreferencesStore(suiteName: suite)
        widgetInstalls = WidgetInstallReporter(analytics: wiring.analytics, preferences: preferences, suiteName: suite)
    }
}

extension AppDependencies {
    /// The app came to the foreground: the real screen size, "app-open", then the widgets seen for the first time. Debug builds
    /// leave the widgets alone, so that a development install never marks them as reported.
    @MainActor
    func reportAppOpen() {
        let scene = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
        if let bounds = scene?.screen.bounds {
            analytics.tracker.setScreen("\(Int(bounds.width))x\(Int(bounds.height))")
        }
        let info = Bundle.main.infoDictionary
        analytics.tracker.track(.appOpen(version: info?["CFBundleShortVersionString"] as? String ?? "0",
                                 build: info?["CFBundleVersion"] as? String ?? "0"))
        #if !DEBUG
        let widgetInstalls = analytics.widgetInstalls
        Task { widgetInstalls.report(await AppAnalytics.installedWidgets()) }
        #endif
    }
}
