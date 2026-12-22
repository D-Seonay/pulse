/// Les identifiants d'accessibilité de l'onglet Profil, pour les tests d'interface.
public enum ProfileIdentifiers {
    /// L'en-tête du profil : présent dès que l'onglet est affiché, il dit qu'on n'est plus sur l'onglet précédent.
    public static let screen = "profile.screen"
    /// « Connecter Apple Santé », sur la page Apple Santé des Paramètres.
    public static let connectHealth = "settings.health.connect"
    /// « Langue », sur la page Affichage des Paramètres : ouvre les réglages d'iOS.
    public static let language = "settings.display.language"
    /// « Importer depuis Hevy », dans Mes données.
    public static let hevyImport = "mydata.hevyImport"
    /// « Revoir les astuces », sur la page Affichage des Paramètres.
    public static let reviewTips = "settings.tips.review"
    /// "Share anonymous usage statistics", on the About page of Settings.
    public static let usageStatistics = "settings.privacy.usageStatistics"
}
