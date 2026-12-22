/// Les sept écrans du premier lancement, dans l'ordre. La valeur brute est ce que le magasin d'étape retient.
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
