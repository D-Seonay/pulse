import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// A routine of « Mes routines », one row of the card: name and summary (« 5 exercices · ~ 65 min · lundi, jeudi »), which open
/// the editor, and on the right a round button that starts the session (strength) or the run. VoiceOver reads the row as one
/// element; the launch is an action on it.
struct RoutineRow: View {
    let routine: RoutineSummary
    /// The program whose routine or run opens in its editor; `nil` when there is no editor to open.
    let programID: UUID?
    /// Starts the routine: the strength session, or the run; `nil` when there is no button.
    let onLaunch: (() -> Void)?

    private var isRun: Bool {
        routine.day.kind == .run
    }

    var body: some View {
        HStack(spacing: 8) {
            summary
            if let onLaunch {
                // VoiceOver already has the action on the row: the button is not added to it a second time.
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

    /// The name and the summary: open the editor when the routine allows it.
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
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Strength: exercises, estimated duration, days. Run: type, goal, days.
    private var subtitle: String {
        TrainText.routineSubtitle(routine)
    }

    /// The same summary spoken in words: « environ 55 minutes » rather than « ~ 55 min ».
    private var spokenSubtitle: String {
        TrainText.routineSubtitleSpoken(routine)
    }
}

private extension View {
    /// The launch as a VoiceOver action of the row, when the routine can be started.
    @ViewBuilder
    func launchAction(named name: String, _ action: (() -> Void)?) -> some View {
        if let action {
            accessibilityAction(named: name, action)
        } else {
            self
        }
    }
}
