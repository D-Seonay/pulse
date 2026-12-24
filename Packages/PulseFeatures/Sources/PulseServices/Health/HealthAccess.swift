import Foundation
import PulseDomain

/// The Apple Health access requested after onboarding: « Connecter Apple Santé », in Settings and on the check-in
/// banner. iOS lists an app in Settings › Health only once the request has been made: someone who skipped the Apple Health step of
/// onboarding otherwise had no way to make it.
///
/// HealthKit never says whether read access is granted: `wasRequested()` only says whether the request was already made on this
/// device, never whether Apple Health is « connecté ».
public struct HealthAccess: Sendable {
    private let source: any HealthSampleSource
    private let cache: any HealthSampleCache
    private let once: any OnceLog
    private let afterRequest: @Sendable () async -> Void
    /// Anonymous usage statistics: whether the request was answered or failed (docs/analytics.md).
    private let analytics: any AnalyticsTracking

    /// `afterRequest`: what the app does once the request is made, before the caller rereads the day (restart the
    /// Apple Health observers, which HealthKit stopped for lack of access).
    public init(source: any HealthSampleSource, cache: any HealthSampleCache, once: any OnceLog,
                afterRequest: @escaping @Sendable () async -> Void = {}, analytics: any AnalyticsTracking = NoAnalytics()) {
        self.source = source
        self.cache = cache
        self.once = once
        self.afterRequest = afterRequest
        self.analytics = analytics
    }

    /// The types whose cached data proves the request: the nights, which Pulse only reads. A run or a weigh-in does not
    /// prove anything: Pulse rereads those it wrote itself in Apple Health, without the read ever having been requested.
    static let provingKinds: [HealthSampleKind] = [.sleep, .sdnn, .restingHeartRate]

    /// True once the request is made on this device. An install from before this setting did not keep it: a night
    /// of Apple Health already in the cache proves it happened, and it is kept at that point. An unreadable cache proves
    /// nothing.
    public func wasRequested() async -> Bool {
        if once.hasHappened(.healthAccessRequest) { return true }
        for kind in Self.provingKinds {
            guard let samples = try? await cache.samples(kind: kind, from: .distantPast, to: .distantFuture),
                  !samples.isEmpty else { continue }
            once.record(.healthAccessRequest)
            return true
        }
        return false
    }

    /// Makes the onboarding access request (the iOS sheet only shows the first time), keeps it, then lets
    /// the app follow up. A request that fails (Apple Health unavailable) is not kept: it is still to do.
    /// The caller then rereads the day, as when returning to the foreground.
    public func request() async throws {
        do {
            try await source.requestAuthorization()
        } catch {
            analytics.track(.healthPermission(.failed, source: .afterOnboarding))
            throw error
        }
        analytics.track(.healthPermission(.requested, source: .afterOnboarding))
        once.record(.healthAccessRequest)
        await afterRequest()
    }
}
