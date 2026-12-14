/// Les réglages de la séance gardés sur cet iPhone (`UserDefaults`, lus par `@AppStorage`) : ils tiennent à la façon de poser
/// le téléphone, pas au profil synchronisé.
public enum LiveSessionPreferences {
    /// Vrai quand le minuteur de repos s'ouvre en plein écran à chaque série validée qui lance un repos (issue #184). Coupé par
    /// défaut : le bandeau suffit, l'anneau ou le bouton « agrandir » ouvre le plein écran à la demande.
    public static let restFullScreenKey = "live.restFullScreen"
}
