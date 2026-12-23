/// The accessibility identifiers of the Stats tab, for the UI tests.
public enum StatsIdentifiers {
    /// The « Statistiques » title: present as soon as the tab is shown, it says we are no longer on the previous tab.
    public static let screen = "stats.screen"
    /// The « Âge de forme » card of the Biometrics view, its « Autoriser la VO2 max » button and its detail screen.
    public static let fitnessAgeCard = "stats.fitnessAge.card"
    public static let fitnessAgeAuthorize = "stats.fitnessAge.authorize"
    public static let fitnessAgeDetail = "stats.fitnessAge.detail"
    /// The sheet of a week recap, the « Bilans de la semaine » row and the list it opens.
    public static let weekReview = "stats.weekReview"
    public static let weekReviewsRow = "stats.weekReviews.row"
    public static let weekReviewsList = "stats.weekReviews.list"
    /// The « Ton année » card at the top of Stats, a page of the year recap and its close button.
    public static let yearReviewCard = "stats.yearReview.card"
    public static let yearReviewPage = "stats.yearReview.page"
    public static let yearReviewClose = "stats.yearReview.close"
    /// The « Ton année » row of the Profile.
    public static let yearReviewRow = "profile.yearReview.row"
}
