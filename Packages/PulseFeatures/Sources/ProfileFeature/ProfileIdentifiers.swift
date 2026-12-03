/// Les identifiants d'accessibilité de l'onglet Profil, pour les tests d'interface.
public enum ProfileIdentifiers {
    /// L'en-tête du profil : présent dès que l'onglet est affiché, il dit qu'on n'est plus sur l'onglet précédent.
    public static let screen = "profile.screen"
    /// « Connecter Apple Santé », dans la section Apple Santé des Paramètres.
    public static let connectHealth = "settings.health.connect"
    /// « Langue », dans la section Affichage des Paramètres : ouvre les réglages d'iOS.
    public static let language = "settings.display.language"
    /// « Importer depuis Hevy », dans Mes données.
    public static let hevyImport = "mydata.hevyImport"
    /// « Revoir les astuces », dans la section Astuces des Paramètres.
    public static let reviewTips = "settings.tips.review"
    /// « Ouvrir Pulse sur la montre au début d'une séance », dans la section Apple Watch des Paramètres.
    public static let watchOpensOnStart = "settings.watch.opensOnStart"
}
