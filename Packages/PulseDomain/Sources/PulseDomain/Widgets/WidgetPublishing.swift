/// Publie l'instantané du jour pour le widget et l'écran verrouillé. Implémenté par l'app au-dessus du groupe d'apps partagé.
public protocol WidgetPublishing: Sendable {
    /// Remplace l'instantané publié et demande au widget de se recharger.
    func publish(_ snapshot: WidgetSnapshot) async
    /// Partage l'ambiance choisie (Ivoire ou Acier) avec les widgets, et les recharge si elle a changé.
    func publishTheme(_ theme: Theme) async
    /// Partage l'apparence choisie (Clair, Sombre ou Système) avec les widgets de l'écran d'accueil, et les recharge si elle a
    /// changé.
    func publishAppearance(_ appearance: Appearance) async
    /// Efface l'instantané, l'ambiance et l'apparence partagées (suppression totale des données).
    func clear() async
}

/// Doublure qui garde les instantanés, les ambiances et les apparences publiés, dans l'ordre, et compte les effacements.
public actor StubWidgetPublisher: WidgetPublishing {
    public private(set) var published: [WidgetSnapshot] = []
    public private(set) var publishedThemes: [Theme] = []
    public private(set) var publishedAppearances: [Appearance] = []
    public private(set) var clearCount = 0

    public init() {}

    public func publish(_ snapshot: WidgetSnapshot) async {
        published.append(snapshot)
    }

    public func publishTheme(_ theme: Theme) async {
        publishedThemes.append(theme)
    }

    public func publishAppearance(_ appearance: Appearance) async {
        publishedAppearances.append(appearance)
    }

    public func clear() async {
        clearCount += 1
    }
}
