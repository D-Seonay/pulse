import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La tuile Musculation (opale) et la tuile Course (obsidienne), côte à côte, empilées aux tailles d'accessibilité.
struct TrainTiles: View {
    let model: TrainModel
    let onOpenToday: () -> Void
    /// Lance la séance du jour ; `nil` quand il n'y a pas de séance de musculation à lancer aujourd'hui.
    let onStart: (() -> Void)?
    /// Lance la course du jour, ou une course libre sans course aujourd'hui.
    var onStartRun: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            StrengthTile(subtitle: model.strengthSubtitle, spokenSubtitle: model.strengthSubtitleSpoken,
                         onOpenToday: onOpenToday, onStart: onStart)
            // Un seul gros bouton noir à l'écran : « Courir » ne l'est que le jour d'une course, où il n'y a pas de « Démarrer ».
            RunTile(subtitle: model.runSubtitle, startLabel: model.runStartLabel, isMainAction: model.runLaunchIsPlanned,
                    onStart: onStartRun)
        }
        // Side by side, both tiles take the height of the taller one: without « Démarrer » the strength tile no longer stops
        // short of the run tile.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// La séance de musculation du jour : toucher la tuile ouvre l'accueil, « Démarrer » lance la séance (un bouton à part).
private struct StrengthTile: View {
    let subtitle: String
    let spokenSubtitle: String
    let onOpenToday: () -> Void
    let onStart: (() -> Void)?

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 10) {
                Button(action: onOpenToday) {
                    VStack(alignment: .leading, spacing: 10) {
                        IconChip(systemName: "dumbbell.fill", tone: .inverted)
                        Text(String(localized: "Musculation", bundle: .module))
                            .font(.headline)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.opalMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .opalClearing()
                    }
                    .frame(maxWidth: .infinity, minHeight: 110, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Musculation : \(spokenSubtitle)", bundle: .module))
                .accessibilityHint(String(localized: "Ouvre l'accueil, où démarrer la séance du jour", bundle: .module))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(TrainIdentifiers.strengthTile)
                if let onStart {
                    Button(String(localized: "Démarrer", bundle: .module), action: onStart)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityLabel(String(localized: "Démarrer la séance du jour", bundle: .module))
                        .accessibilityIdentifier(TrainIdentifiers.strengthStart)
                }
            }
        }
    }
}

/// La course du jour ou la prochaine, d'après la semaine datée. « Courir » lance celle d'aujourd'hui, ou une course libre quand elle
/// tombe un autre jour : la tuile informe, le bouton à part lance.
private struct RunTile: View {
    /// « Sortie facile · aujourd'hui », « Fractionné · prévue demain », « Sortie longue · prévue samedi ».
    let subtitle: String
    /// Ce que le bouton lance, dit à VoiceOver.
    let startLabel: String
    /// La course est la séance du jour : son bouton est le bouton principal de l'écran ; sinon il est secondaire.
    let isMainAction: Bool
    let onStart: () -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    IconChip(systemName: "figure.run")
                    Text(String(localized: "Course", bundle: .module))
                        .font(.headline)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 110, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Course : \(subtitle)", bundle: .module))
                .accessibilityIdentifier(TrainIdentifiers.runTile)
                runButton
                    .accessibilityLabel(startLabel)
                    .accessibilityIdentifier(TrainIdentifiers.runStart)
            }
        }
    }
}

private extension RunTile {
    @ViewBuilder
    var runButton: some View {
        let button = Button(String(localized: "Courir", bundle: .module), action: onStart)
        if isMainAction {
            button.buttonStyle(PrimaryButtonStyle())
        } else {
            button.buttonStyle(SecondaryButtonStyle())
        }
    }
}

extension Weekday {
    /// Le jour en toutes lettres et en minuscules, pour une phrase : « mercredi ».
    var trainName: String {
        switch self {
        case .monday: String(localized: "lundi", bundle: .module)
        case .tuesday: String(localized: "mardi", bundle: .module)
        case .wednesday: String(localized: "mercredi", bundle: .module)
        case .thursday: String(localized: "jeudi", bundle: .module)
        case .friday: String(localized: "vendredi", bundle: .module)
        case .saturday: String(localized: "samedi", bundle: .module)
        case .sunday: String(localized: "dimanche", bundle: .module)
        }
    }
}
