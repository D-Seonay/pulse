/// The seven first-launch screens, in order. The raw value is what the step store keeps.
public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome
    case health
    case profile
    case goals
    case constraints
    case program
    case calibration
}

extension OnboardingStep {
    /// The step's name in usage statistics: "welcome", "health"… (docs/analytics.md).
    var analyticsName: String {
        String(describing: self)
    }
}
