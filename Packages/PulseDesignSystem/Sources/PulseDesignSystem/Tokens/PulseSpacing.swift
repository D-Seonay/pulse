import CoreGraphics

/// L'échelle d'espacement : 2, 4, 8, 12, 16, 24. Un `spacing:` ou un `.padding(` prend une de ces valeurs plutôt qu'un nombre
/// choisi à l'œil (6, 10, 14…), pour que deux écrans voisins respirent pareil. À migrer au fil des écrans touchés.
public enum PulseSpacing {
    /// 2 : entre un chiffre et son unité, entre deux lignes d'un même bloc.
    public static let xxs: CGFloat = 2
    /// 4 : entre un titre et son sous-titre.
    public static let xs: CGFloat = 4
    /// 8 : entre deux éléments d'une ligne, entre deux pastilles.
    public static let sm: CGFloat = 8
    /// 12 : entre les blocs d'une carte.
    public static let md: CGFloat = 12
    /// 16 : la marge d'une carte et l'écart entre deux cartes (`PulseMetrics.spacing`).
    public static let lg: CGFloat = 16
    /// 24 : entre deux sections d'un écran.
    public static let xl: CGFloat = 24
}
