import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetKit

/// Le widget moyen de l'écran d'accueil pour la séance du jour (maquette `ios-accueil`) :
/// cartographie musculaire, titre de séance, badge ajustée, métadonnées et action.
/// Quand il y a une séance à lancer (`startsSession`), l'action est un vrai bouton : `startButton` habille le libellé
/// (`TodaySessionStartLabel`) d'un `Button(intent:)` de l'extension, que le paquet ne connaît pas. Sinon, une ligne « Ouvrir
/// Pulse » sans air de bouton : c'est le widget entier qui ouvre l'app.
public struct TodaySessionWidgetMediumView<StartButton: View>: View {
    private let content: TodaySessionWidgetContent
    private let startButton: (TodaySessionStartLabel) -> StartButton

    public init(
        content: TodaySessionWidgetContent,
        @ViewBuilder startButton: @escaping (TodaySessionStartLabel) -> StartButton
    ) {
        self.content = content
        self.startButton = startButton
    }

    public var body: some View {
        TodaySessionWidgetMediumViewBody(content: content, startButton: startButton)
            .dynamicTypeSize(...WidgetTypeCap.sessionMedium)
    }
}

public extension TodaySessionWidgetMediumView where StartButton == TodaySessionStartLabel {
    /// Le libellé seul, sans bouton : pour les aperçus.
    init(content: TodaySessionWidgetContent) {
        self.init(content: content) { $0 }
    }
}

/// Le libellé du bouton « Démarrer » : une capsule pleine de l'accent en couleur pleine. En monochrome (widget teinté,
/// transparent, en veille), une capsule cernée : le texte se perdrait dans l'aplat, aplati à la même teinte que lui.
public struct TodaySessionStartLabel: View {
    let text: String

    @Environment(\.pulseTheme) private var theme
    @Environment(\.pulseMonochrome) private var isMonochrome
    @ScaledMetric(relativeTo: .caption) private var textSize = 12.5
    @ScaledMetric(relativeTo: .caption2) private var iconSize = 11

    public var body: some View {
        let palette = PulsePalette.accent(for: theme)
        HStack(spacing: 6) {
            Image(systemName: "play.fill")
                .font(.system(size: iconSize, weight: .bold))
            Text(text)
                .font(.system(size: textSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 30)
        .foregroundStyle(isMonochrome ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(palette.accentInk)))
        .background {
            if isMonochrome {
                Capsule()
                    .strokeBorder(.foreground, lineWidth: 1.5)
            } else {
                Capsule()
                    .fill(Color(palette.accent))
            }
        }
        .contentShape(Capsule())
        .widgetAccentable()
    }
}

/// Le contenu de la vue, plafonné par `TodaySessionWidgetMediumView` : ses `@ScaledMetric` lisent la taille déjà plafonnée.
struct TodaySessionWidgetMediumViewBody<StartButton: View>: View {
    /// L'ambiance choisie dans l'app, posée par l'extension.
    @Environment(\.pulseTheme) private var theme
    @Environment(\.pulseMonochrome) private var isMonochrome
    let content: TodaySessionWidgetContent
    let startButton: (TodaySessionStartLabel) -> StartButton

    @ScaledMetric(relativeTo: .body) private var restIconSize = 26
    @ScaledMetric(relativeTo: .headline) private var titleSize = 16
    @ScaledMetric(relativeTo: .caption) private var metaSize = 12
    @ScaledMetric(relativeTo: .caption2) private var tagSize = 11
    @ScaledMetric(relativeTo: .caption) private var openSize = 12.5

    var body: some View {
        HStack(spacing: 14) {
            muscleMap
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                summary
                Spacer(minLength: 2)
                action
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // VoiceOver lit la séance d'un bloc, puis atteint le bouton « Démarrer » à part.
        .accessibilityElement(children: .contain)
    }

    private var ink: WidgetInk { WidgetInk(isMonochrome: isMonochrome) }

    @ViewBuilder
    private var muscleMap: some View {
        if !content.muscleLevels.isEmpty {
            MuscleMapView(levels: content.muscleLevels, label: content.title, height: 98)
                .environment(\.muscleMapFigure, content.muscleMapFigure)
                .frame(width: 88)
        } else {
            ZStack {
                restDisc
                    .frame(width: 64, height: 64)
                // Sans séance chargée, une flèche de rechargement plutôt que le lit du jour de repos.
                Image(systemName: content.isReady ? "bed.double.fill" : "arrow.clockwise")
                    .font(.system(size: restIconSize))
                    .foregroundStyle(ink.muted)
            }
            .frame(width: 88)
        }
    }

    /// Le disque sous l'icône du repos : la surface 2 en couleur pleine, un contour pâle en monochrome.
    @ViewBuilder
    private var restDisc: some View {
        if isMonochrome {
            Circle()
                .strokeBorder(.foreground, lineWidth: 1)
                .opacity(0.4)
        } else {
            Circle()
                .fill(PulsePalette.surface2)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            headerRow
            Text(content.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(ink.text)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text(content.metaText)
                .font(.system(size: metaSize))
                .foregroundStyle(ink.text2)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Text(TodaySessionWidgetContent.displayName)
                .widgetEyebrow(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if content.isAdjusted {
                adjustedTag
            }
        }
    }

    private var adjustedTag: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
            // The same flag reads « allégée » on the lock screen, the week and recovery widgets: one word everywhere.
            Text(String(localized: "Allégée", bundle: .module))
        }
        .font(.system(size: tagSize, weight: .bold))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(ink.accent(PulsePalette.accent(for: theme)))
        .background { WidgetPillBackground(palette: PulsePalette.accent(for: theme)) }
        .widgetAccentable()
    }

    /// Le vrai bouton quand il y a une séance à lancer ; sinon une ligne qui dit ce que fait le toucher : ouvrir l'app.
    @ViewBuilder
    private var action: some View {
        if content.startsSession {
            startButton(TodaySessionStartLabel(text: content.actionText))
        } else {
            Label(content.actionText, systemImage: "arrow.up.forward.app")
                .font(.system(size: openSize, weight: .semibold))
                .foregroundStyle(ink.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minHeight: 30, alignment: .leading)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Moyen Séance du jour") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Moyen Séance du jour, monochrome") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .environment(\.pulseMonochrome, true)
        .padding(16)
        .frame(width: 338, height: 158)
        .background(.black)
        .environment(\.colorScheme, .dark)
}

#Preview("Moyen Séance du jour, pas encore prête") {
    TodaySessionWidgetMediumView(content: .make(snapshot: nil, at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Moyen Séance du jour, accessibilité 3") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}
