import Foundation
import Observation
import PulseDomain
import PulseServices

/// The state of the Profile page (spec M7 §13): the summary (identity, streak, score, records, showcase), the weight and the
/// alert for a lasting iCloud sync failure.
@MainActor
@Observable
public final class ProfileModel {
    public private(set) var summary: ProfileSummary?
    public private(set) var body: BodyOverview?
    public private(set) var errorMessage: String?
    public private(set) var hasLoaded = false
    /// iCloud sync has been failing for more than a day: the only time the page mentions it, under « Mes données ».
    public private(set) var syncWarning: String?
    /// One more failed read: the same error seen again is announced again.
    public private(set) var failureCount = 0
    /// The year recap announcement (Stats' year in December and January, the last finished year otherwise); `nil`: no
    /// « Ton année » row.
    public private(set) var yearSummary: YearReviewSummary?

    @ObservationIgnored let environment: ProfileEnvironment
    /// Tells the app that a setting rewrote the profile (theme, first name); called by the screens pushed from the page.
    @ObservationIgnored let onProfileSaved: @MainActor (UserProfile) -> Void
    @ObservationIgnored private var isLoading = false
    /// A request that arrived during a read: the read in progress runs another at the end.
    @ObservationIgnored private var needsReload = false

    public init(environment: ProfileEnvironment, onProfileSaved: @escaping @MainActor (UserProfile) -> Void) {
        self.environment = environment
        self.onProfileSaved = onProfileSaved
    }

    /// A setting saved from Settings: the app always receives it (theme, first name). The page only reloads if the first name
    /// changed, the only summary field a setting touches.
    public func settingsSaved(_ profile: UserProfile) async {
        onProfileSaved(profile)
        guard profile.firstName != summary?.firstName else { return }
        await load()
    }

    /// Reloads the summary and the weight. A call during a read returns immediately, and the read in progress runs another at the
    /// end (a weigh-in or a setting that arrived meanwhile is seen); if the read fails, the page keeps its last state and
    /// shows an error.
    public func load() async {
        guard !isLoading else {
            needsReload = true
            return
        }
        isLoading = true
        defer { isLoading = false }
        repeat {
            needsReload = false
            do {
                async let summary = environment.profile.summary()
                async let body = environment.body.overview()
                // Both or neither: the page does not mix a new read with an old one.
                (self.summary, self.body) = try await (summary, body)
                errorMessage = nil
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu lire ton profil.", bundle: .module)
                failureCount += 1
            }
        } while needsReload
        syncWarning = CloudSyncText.durableWarning(await environment.cloudSync.status(), now: environment.now())
        // A read that fails removes the row, without a message: the rest of the page does not depend on it.
        yearSummary = try? await environment.yearReview?.profileSummary()
        hasLoaded = true
    }
}
