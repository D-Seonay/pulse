/// The accessibility identifiers of the Profile tab, for the UI tests.
public enum ProfileIdentifiers {
    /// The profile header: present as soon as the tab is displayed, it says we are no longer on the previous tab.
    public static let screen = "profile.screen"
    /// « Connecter Apple Santé », on the Apple Health page of Settings.
    public static let connectHealth = "settings.health.connect"
    /// « Langue », on the Display page of Settings: opens the iOS settings.
    public static let language = "settings.display.language"
    /// « Importer depuis Hevy », in My Data.
    public static let hevyImport = "mydata.hevyImport"
    /// « Revoir les astuces », on the Display page of Settings.
    public static let reviewTips = "settings.tips.review"
    /// "Share anonymous usage statistics", on the About page of Settings.
    public static let usageStatistics = "settings.privacy.usageStatistics"
}
