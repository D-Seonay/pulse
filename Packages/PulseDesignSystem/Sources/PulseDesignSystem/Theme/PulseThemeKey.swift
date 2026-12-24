import PulseDomain
import SwiftUI

public extension EnvironmentValues {
    /// The active theme, injected from `UserProfile.theme`.
    @Entry var pulseTheme: Theme = .amber
}
