/// Les identifiants d'accessibilité de l'onglet Stats, pour les tests d'interface.
public enum StatsIdentifiers {
    /// Le titre « Statistiques » : présent dès que l'onglet est affiché, il dit qu'on n'est plus sur l'onglet précédent.
    public static let screen = "stats.screen"
    /// La carte « Âge de forme » de la vue Biométrie, son bouton « Autoriser la VO2 max » et son écran de détail.
    public static let fitnessAgeCard = "stats.fitnessAge.card"
    public static let fitnessAgeAuthorize = "stats.fitnessAge.authorize"
    public static let fitnessAgeDetail = "stats.fitnessAge.detail"
    /// La feuille d'un bilan de la semaine, la ligne « Bilans de la semaine » et la liste qu'elle ouvre.
    public static let weekReview = "stats.weekReview"
    public static let weekReviewsRow = "stats.weekReviews.row"
    public static let weekReviewsList = "stats.weekReviews.list"
    /// La carte « Ton année » en tête de Stats, une page du bilan de l'année et sa fermeture.
    public static let yearReviewCard = "stats.yearReview.card"
    public static let yearReviewPage = "stats.yearReview.page"
    public static let yearReviewClose = "stats.yearReview.close"
    /// La ligne « Ton année » du Profil.
    public static let yearReviewRow = "profile.yearReview.row"
}
