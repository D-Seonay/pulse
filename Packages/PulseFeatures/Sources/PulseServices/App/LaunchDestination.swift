import Foundation
import PulseDomain

/// Where the app opens: Today until onboarding is finished, the tabs afterwards.
public enum LaunchDestination: Sendable, Equatable {
    case onboarding
    case main
    /// Storage could not be opened, or the profile could not be read: neither onboarding, which would suggest everything is lost
    /// and would save into the void, nor the tabs.
    case storageUnavailable

    public static func resolve(profile: UserProfile?) -> LaunchDestination {
        profile?.onboardingCompletedAt != nil ? .main : .onboarding
    }

    /// `storeOpened` is false when the app runs on the in-memory fallback store. A profile that failed to read is not an absent
    /// profile.
    public static func resolve(storeOpened: Bool, profile: Result<UserProfile?, any Error>) -> LaunchDestination {
        guard storeOpened, case .success(let profile) = profile else { return .storageUnavailable }
        return resolve(profile: profile)
    }
}
