import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Strength tile (opal) and the Run tile (obsidian), side by side, stacked at accessibility sizes.
struct TrainTiles: View {
    let model: TrainModel
    let onOpenToday: () -> Void
    /// Starts today's session; `nil` when there is no strength session to start today.
    let onStart: (() -> Void)?
    /// Starts today's run, or a free run when there is no run today.
    var onStartRun: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            StrengthTile(subtitle: model.strengthSubtitle, spokenSubtitle: model.strengthSubtitleSpoken,
                         onOpenToday: onOpenToday, onStart: onStart)
            // Only one big black button on the screen: « Courir » is one only on a run day, when there is no « Démarrer ».
            RunTile(subtitle: model.runSubtitle, startLabel: model.runStartLabel, isMainAction: model.runLaunchIsPlanned,
                    onStart: onStartRun)
        }
        // Side by side, both tiles take the height of the taller one: without « Démarrer » the strength tile no longer stops
        // short of the run tile.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Today's strength session: tapping the tile opens Today, « Démarrer » starts the session (a separate button).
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
                            .fixedSize(horizontal: false, vertical: true)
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

/// Today's run or the next one, from the dated week. « Courir » starts today's, or a free run when it falls on another
/// day: the tile informs, the separate button starts.
private struct RunTile: View {
    /// « Sortie facile · aujourd'hui », « Fractionné · prévue demain », « Sortie longue · prévue samedi ».
    let subtitle: String
    /// What the button starts, spoken to VoiceOver.
    let startLabel: String
    /// The run is today's session: its button is the main button of the screen; otherwise it is secondary.
    let isMainAction: Bool
    let onStart: () -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    IconChip(systemName: "figure.run")
                    Text(String(localized: "Course", bundle: .module))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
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
    /// The day written out in full and in lowercase, for a sentence: « mercredi ».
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
