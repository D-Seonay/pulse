import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Une routine de « Mes routines », une ligne de la carte : nom et résumé (« 5 exercices · ~ 65 min · lundi, jeudi »), qui ouvrent
/// l'éditeur, et à droite un bouton rond qui lance la séance (musculation) ou la course. VoiceOver lit la ligne en un élément ; le
/// lancement y est une action.
struct RoutineRow: View {
    let routine: RoutineSummary
    /// Le programme dont la routine ou la course s'ouvre dans son éditeur ; `nil` sans éditeur à ouvrir.
    let programID: UUID?
    /// Lance la routine : la séance de musculation, ou la course ; `nil` sans bouton.
    let onLaunch: (() -> Void)?

    private var isRun: Bool {
        routine.day.kind == .run
    }

    var body: some View {
        HStack(spacing: 8) {
            summary
            if let onLaunch {
                // VoiceOver a déjà l'action sur la ligne : le bouton ne s'y ajoute pas une seconde fois.
                Button(action: onLaunch) {
                    IconChip(systemName: isRun ? "figure.run" : "play.fill", size: 36)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityHidden(true)
                .accessibilityIdentifier(TrainIdentifiers.routineLaunchPrefix + routine.day.id.uuidString)
            }
        }
        .pulseListRow()
    }

    private var launchLabel: String {
        isRun ? String(localized: "Lancer la course \(routine.day.name)", bundle: .module)
            : String(localized: "Lancer \(routine.day.name)", bundle: .module)
    }

    /// Le nom et le résumé : ouvrent l'éditeur quand la routine s'y prête.
    @ViewBuilder
    private var summary: some View {
        let label = String(localized: "\(routine.day.name), \(spokenSubtitle)", bundle: .module)
        if let programID {
            NavigationLink(value: isRun ? TrainDestination.run(program: programID, day: routine.day.id)
                               : TrainDestination.routine(program: programID, day: routine.day.id)) {
                summaryContent
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint(isRun ? String(localized: "Ouvre l'éditeur de la course", bundle: .module)
                                : String(localized: "Ouvre l'éditeur de la routine", bundle: .module))
            .accessibilityAddTraits(.isButton)
            .launchAction(named: launchLabel, onLaunch)
            .accessibilityIdentifier(TrainIdentifiers.routinePrefix + routine.day.id.uuidString)
        } else {
            summaryContent
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .launchAction(named: launchLabel, onLaunch)
                .accessibilityIdentifier(TrainIdentifiers.routinePrefix + routine.day.id.uuidString)
        }
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(routine.day.name)
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Musculation : exercices, durée estimée, jours. Course : type, objectif, jours.
    private var subtitle: String {
        TrainText.routineSubtitle(routine)
    }

    /// Le même résumé dit en mots : « environ 55 minutes » plutôt que « ~ 55 min ».
    private var spokenSubtitle: String {
        TrainText.routineSubtitleSpoken(routine)
    }
}

private extension View {
    /// Le lancement en action VoiceOver de la ligne, quand la routine se lance.
    @ViewBuilder
    func launchAction(named name: String, _ action: (() -> Void)?) -> some View {
        if let action {
            accessibilityAction(named: name, action)
        } else {
            self
        }
    }
}
