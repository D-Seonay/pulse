import Foundation
import PulseDesignSystem
import PulseDomain

/// Les données affichées par le widget Séance du jour : titre, statut d'ajustement, métadonnées
/// et cartographie musculaire.
public struct TodaySessionWidgetContent: Sendable, Equatable {
    public static let kind = "TodaySessionWidget"

    public static var displayName: String {
        String(localized: "Séance du jour", bundle: .module)
    }

    public static var summary: String {
        String(localized: "Ta séance prévue, ses muscles ciblés et son volume.", bundle: .module)
    }

    public var title: String
    public var isAdjusted: Bool
    public var isLightened: Bool
    public var isRest: Bool
    public var metaText: String
    public var buttonText: String
    public var muscleLevels: [MuscleMapRegion: Int]
    public var accessoryTitle: String
    public var accessorySubtitle: String
    public var accessoryDetail: String
    public var inlineText: String
    public var accessibilityLabel: String
    /// La silhouette de la carte, celle du profil quand l'instantané la donne.
    public var muscleMapFigure: MuscleMapFigure
    /// Faux sans instantané du jour : le widget invite à ouvrir l'app au lieu de montrer une séance.
    public var isReady: Bool

    public init(
        title: String,
        isAdjusted: Bool,
        isLightened: Bool,
        isRest: Bool,
        metaText: String,
        buttonText: String,
        muscleLevels: [MuscleMapRegion: Int],
        accessoryTitle: String,
        accessorySubtitle: String,
        accessoryDetail: String,
        inlineText: String,
        accessibilityLabel: String,
        muscleMapFigure: MuscleMapFigure = .female,
        isReady: Bool = true
    ) {
        self.title = title
        self.isAdjusted = isAdjusted
        self.isLightened = isLightened
        self.isRest = isRest
        self.metaText = metaText
        self.buttonText = buttonText
        self.muscleLevels = muscleLevels
        self.accessoryTitle = accessoryTitle
        self.accessorySubtitle = accessorySubtitle
        self.accessoryDetail = accessoryDetail
        self.inlineText = inlineText
        self.accessibilityLabel = accessibilityLabel
        self.muscleMapFigure = muscleMapFigure
        self.isReady = isReady
    }

    /// La séance de l'instantané du jour. Sans instantané du jour, le widget le dit au lieu d'inventer une séance.
    public static func make(snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar) -> TodaySessionWidgetContent {
        guard let snapshot, calendar.isDate(snapshot.day, inSameDayAs: date) else { return notReady }

        let figure = snapshot.muscleMapFigure ?? .female
        guard let sessionTitle = snapshot.sessionTitle, !sessionTitle.isEmpty else {
            let restTitle = String(localized: "Jour de repos", bundle: .module)
            let restMeta = String(localized: "Récupération active", bundle: .module)
            let spoken = String(localized: "Séance du jour : jour de repos", bundle: .module)
            return TodaySessionWidgetContent(
                title: restTitle,
                isAdjusted: false,
                isLightened: false,
                isRest: true,
                metaText: restMeta,
                buttonText: String(localized: "Voir", bundle: .module),
                muscleLevels: [:],
                accessoryTitle: restTitle,
                accessorySubtitle: restMeta,
                accessoryDetail: String(localized: "Aucune séance", bundle: .module),
                inlineText: restTitle,
                accessibilityLabel: spoken,
                muscleMapFigure: figure
            )
        }

        let isAdjusted = snapshot.isLightened
        let detail = snapshot.sessionDetail
        let state = isAdjusted ? String(localized: "allégée", bundle: .module) : String(localized: "comme prévu", bundle: .module)
        let meta = [detail, state].compactMap { $0 }.joined(separator: " · ")
        let levels = defaultMuscleLevels(for: sessionTitle)
        let inline = detail.map { "\(sessionTitle) · \($0)" } ?? sessionTitle
        let spoken = String(localized: "Séance du jour : \(sessionTitle), \(meta)", bundle: .module)

        return TodaySessionWidgetContent(
            title: sessionTitle,
            isAdjusted: isAdjusted,
            isLightened: snapshot.isLightened,
            isRest: false,
            metaText: meta,
            buttonText: String(localized: "Démarrer", bundle: .module),
            muscleLevels: levels,
            accessoryTitle: sessionTitle,
            accessorySubtitle: meta,
            accessoryDetail: isAdjusted ? String(localized: "Ajustée à ta forme", bundle: .module) : "",
            inlineText: inline,
            accessibilityLabel: spoken,
            muscleMapFigure: figure
        )
    }

    /// Un exemple, pour la galerie de widgets et le gabarit avant le premier chargement.
    public static func sample(at date: Date, calendar: Calendar) -> TodaySessionWidgetContent {
        let title = String(localized: "Pectoraux et triceps", bundle: .module)
        let meta = String(localized: "14 séries · 55 min · RPE 7,5", bundle: .module)
        let sub = String(localized: "14 séries · allégée", bundle: .module)
        let detail = String(localized: "RPE max 7,5", bundle: .module)
        let inline = String(localized: "\(title) · 14 séries", bundle: .module)
        let spoken = String(
            localized: "Séance du jour : \(title), 14 séries, 55 minutes, RPE 7,5",
            bundle: .module
        )
        return TodaySessionWidgetContent(
            title: title,
            isAdjusted: true,
            isLightened: true,
            isRest: false,
            metaText: meta,
            buttonText: String(localized: "Démarrer", bundle: .module),
            muscleLevels: defaultMuscleLevels(for: title),
            accessoryTitle: title,
            accessorySubtitle: sub,
            accessoryDetail: detail,
            inlineText: inline,
            accessibilityLabel: spoken
        )
    }

    /// Pas encore d'instantané du jour : l'app ne s'est pas ouverte aujourd'hui, ou n'a pas encore écrit la séance.
    static var notReady: TodaySessionWidgetContent {
        let title = String(localized: "Séance pas encore prête", bundle: .module)
        let hint = String(localized: "Ouvre Pulse pour la charger", bundle: .module)
        return TodaySessionWidgetContent(
            title: title, isAdjusted: false, isLightened: false, isRest: false, metaText: hint,
            buttonText: String(localized: "Ouvrir Pulse", bundle: .module), muscleLevels: [:],
            accessoryTitle: displayName, accessorySubtitle: title, accessoryDetail: hint, inlineText: title,
            accessibilityLabel: String(localized: "Séance du jour pas encore prête. Ouvre Pulse pour la charger", bundle: .module),
            isReady: false)
    }

    static func defaultMuscleLevels(for sessionTitle: String) -> [MuscleMapRegion: Int] {
        let lower = sessionTitle.lowercased()
        if lower.contains("push") || lower.contains("pec") || lower.contains("pector") {
            return [.chest: 4, .triceps: 3, .frontDeltoid: 2]
        }
        if lower.contains("pull") || lower.contains("dos") || lower.contains("tirage") {
            return [.upperBack: 4, .trapezius: 3, .biceps: 2]
        }
        if lower.contains("leg") || lower.contains("jambe") || lower.contains("squat") {
            return [.quadriceps: 4, .hamstring: 3, .gluteal: 3, .calves: 2]
        }
        if lower.contains("run") || lower.contains("course") || lower.contains("endurance") {
            return [.quadriceps: 3, .calves: 3, .gluteal: 2]
        }
        return [.chest: 4, .triceps: 3, .frontDeltoid: 2]
    }
}
