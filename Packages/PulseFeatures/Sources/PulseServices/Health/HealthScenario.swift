/// The named data sets of the fake Apple Health source, used by tests, previews and the UI test.
public enum HealthScenario: String, CaseIterable, Sendable {
    /// Excellent night of the day, full baseline: optimal score.
    case goodNight
    /// Short, restless night of the day: moderate fatigue.
    case badNight
    /// Like `goodNight`, without an HRV measurement.
    case missingHRV
    /// Only the last three nights, watch worn but sleep tracking off: neither baseline nor sleep, check-in
    /// requested.
    case threeNights
    /// The iPhone's sleep, no watch: 60 nights of sleep, no HRV or resting heart rate. Score measured on sleep alone.
    case sleepOnly
    /// No data.
    case noData
}
