/// Ce que la personne a dit du check-in, gardé sur cet iPhone (`UserDefaults`, lu par `@AppStorage`).
public enum CheckInPreferences {
    /// Vrai quand la personne a dit ne porter ni montre ni bracelet : la bannière du check-in de l'accueil ne lui demande plus
    /// chaque matin si sa montre est déchargée, ni de connecter Apple Santé pour mesurer sa récupération. Réglages → Apple Santé
    /// la remet.
    public static let noWatchKey = "checkIn.noWatch"
}
