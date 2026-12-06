import AppIntents
import PulseDesignSystem
import PulseDomain
import PulseLiveActivity
import SwiftUI
import WidgetFeature

/// Les couleurs de la Live Activity de course : une seule couleur signal, celle de la course. L'activité est toujours sombre (fond
/// noir) : la couleur de la course est fixée à son tirage sombre, comme `SessionActivityStyle`.
enum RunActivityStyle {
    static let accent = Color(PulsePalette.runRGBA)
    static let accentInk = Color(PulsePalette.liveBackgroundRGBA)
}

/// L'état affiché de l'activité de course : l'identifiant vient des attributs, le reste de `ContentState`. Une activité périmée
/// hors pause (`staleDate` dépassée : plus aucune mise à jour, l'app a été arrêtée) est « interrompue » : le temps se fige sur
/// la dernière mise à jour et le bouton Pause laisse la place à une invitation à ouvrir Pulse.
struct RunActivityModel {
    let sessionID: UUID
    let content: PulseRunAttributes.ContentState
    var isStale = false

    var title: String { content.title }
    var isPaused: Bool { content.isPaused }
    var isInterrupted: Bool { RunActivityText.isInterrupted(isStale: isStale, isPaused: isPaused) }

    /// Le minuteur système part de cette date ; `nil` en pause ou interrompue (ou sans date, par prudence) : on affiche alors
    /// le temps figé.
    var timerStart: Date? { isPaused || isInterrupted ? nil : content.timerStart }

    var state: RunActivityState {
        RunActivityState(sessionID: sessionID, title: title, timerStart: content.timerStart,
                         frozenElapsedSeconds: content.frozenElapsedSeconds, distanceMeters: content.distanceMeters,
                         averagePaceSecondsPerKm: content.averagePaceSecondsPerKm, isPaused: isPaused, interval: interval)
    }

    /// Le bloc en cours d'un fractionné guidé, relu depuis les champs à plat de `ContentState` comme l'app les a écrits ; `nil`
    /// pour une course libre.
    var interval: RunActivityInterval? {
        RunActivityIntervalFields(kind: content.intervalKind, repetition: content.intervalRepetition,
                                  repetitions: content.intervalRepetitions, seconds: content.intervalSeconds,
                                  meters: content.intervalMeters, endsAt: content.intervalEndsAt).interval(isPaused: isPaused)
    }

    /// « Effort 3/8 · 400 m » ; le titre de la course sans fractionné guidé.
    var headline: String { interval.map(RunActivityText.block) ?? title }

    var distanceText: String { RunActivityText.distance(content.distanceMeters) }
    var paceText: String { RunActivityText.pace(content.averagePaceSecondsPerKm) }

    /// Ce que VoiceOver lit pour le titre, la distance et l'allure ; le minuteur système lit lui-même le temps en marche.
    var spokenLabel: String { RunActivityText.accessibilityLabel(state, isInterrupted: isInterrupted) }

    /// « En pause » ou « Interrompue », sous le temps figé ; `nil` quand la course tourne.
    var statusTitle: String? {
        if isPaused { return RunActivityText.pausedTitle }
        return isInterrupted ? RunActivityText.interruptedTitle : nil
    }

    /// L'icône de la Dynamic Island compacte et minimale quand le temps est figé ; `nil` quand la course tourne.
    var statusSymbol: String? {
        if isPaused { return "pause.fill" }
        return isInterrupted ? "exclamationmark.triangle.fill" : nil
    }
}

/// Le temps de la course : minuteur système en mouvement, temps figé en pause.
struct RunClockText: View {
    let state: RunActivityModel

    var body: some View {
        Group {
            if let timerStart = state.timerStart {
                Text(timerInterval: timerStart...Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            } else {
                Text(RunActivityText.elapsed(seconds: state.content.frozenElapsedSeconds))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// Le bouton Pause ou Reprendre. Reprendre est le bouton plein : c'est l'action à faire quand la course est arrêtée.
struct RunToggleButton: View {
    let isPaused: Bool

    var body: some View {
        if isPaused {
            button(intent: RunResumeIntent(), title: RunActivityText.resumeTitle, label: RunActivityText.resumeLabel, isPrimary: true)
        } else {
            button(intent: RunPauseIntent(), title: RunActivityText.pauseTitle, label: RunActivityText.pauseLabel, isPrimary: false)
        }
    }

    private func button<Intent: AppIntent>(intent: Intent, title: String, label: String, isPrimary: Bool) -> some View {
        Button(intent: intent) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isPrimary ? RunActivityStyle.accentInk : .white)
                .background(isPrimary ? RunActivityStyle.accent : .white.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// « En pause » ou « Interrompue », sous le temps figé.
struct RunStatusBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(RunActivityStyle.accent)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}

/// Le titre, la distance et l'allure, lus d'un seul tenant par VoiceOver.
struct RunTitleAndMetrics: View {
    let state: RunActivityModel
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack(spacing: 6) {
                Text(state.headline)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !state.isInterrupted, let endsAt = state.interval?.endsAt {
                    // Le compte à rebours du bloc en temps, tenu par le système entre deux mises à jour.
                    Text(timerInterval: min(Date.now, endsAt)...endsAt, countsDown: true, showsHours: false)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(RunActivityStyle.accent)
                        .lineLimit(1)
                        .frame(maxWidth: 56, alignment: .leading)
                }
            }
            Text(verbatim: "\(state.distanceText) · \(state.paceText)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.spokenLabel)
    }
}

/// Le temps et, en pause ou interrompue, son état dessous : un seul élément pour VoiceOver quand le temps est figé (il est déjà
/// dans le libellé des métriques), le minuteur système en marche.
struct RunClockBlock: View {
    let state: RunActivityModel
    let font: Font

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            RunClockText(state: state)
                .font(font)
                .foregroundStyle(RunActivityStyle.accent)
                .accessibilityHidden(state.statusTitle != nil)
            if let title = state.statusTitle {
                RunStatusBadge(title: title)
            }
        }
    }
}

/// Sous une activité interrompue, à la place du bouton : plus rien n'enregistre la course, Pulse la retrouve à l'ouverture.
struct RunInterruptedHint: View {
    var body: some View {
        Text(RunActivityText.interruptedHint)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// Le bouton Pause ou Reprendre ; interrompue, l'invitation à ouvrir Pulse.
struct RunActivityAction: View {
    let state: RunActivityModel

    var body: some View {
        if state.isInterrupted {
            RunInterruptedHint()
        } else {
            RunToggleButton(isPaused: state.isPaused)
        }
    }
}

/// L'écran verrouillé : icône, titre, distance et allure, temps, et le bouton Pause ou Reprendre.
struct RunLockScreenView: View {
    let state: RunActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "figure.run")
                    .font(.title2)
                    .foregroundStyle(RunActivityStyle.accent)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                RunTitleAndMetrics(state: state, spacing: 4)
                Spacer(minLength: 8)
                RunClockBlock(state: state, font: PulseFont.value(.largeTitle))
            }
            RunActivityAction(state: state)
        }
        .padding(16)
        // L'écran verrouillé de la Live Activity plafonne à 160 pt de haut : au-delà, le bouton serait rogné.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// À gauche de la Dynamic Island étendue : l'icône de la course.
struct RunIslandLeading: View {
    var body: some View {
        Image(systemName: "figure.run")
            .font(.title3)
            .foregroundStyle(RunActivityStyle.accent)
            .accessibilityHidden(true)
            .sessionActivityDark()
    }
}

/// À droite de la Dynamic Island étendue : le temps, et son état en pause ou interrompue.
struct RunIslandTrailing: View {
    let state: RunActivityModel

    var body: some View {
        RunClockBlock(state: state, font: PulseFont.value(.title))
            .sessionActivityDark()
    }
}

/// Sous la Dynamic Island étendue : titre, distance, allure et le bouton.
struct RunIslandBottom: View {
    let state: RunActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RunTitleAndMetrics(state: state, spacing: 2)
            RunActivityAction(state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sessionActivityDark()
    }
}

/// À droite de la Dynamic Island compacte : le temps, ou l'icône de son état en pause ou interrompue.
struct RunCompactTime: View {
    let state: RunActivityModel

    var body: some View {
        Group {
            if let symbol = state.statusSymbol {
                Image(systemName: symbol)
                    .accessibilityLabel(state.statusTitle ?? "")
            } else {
                RunClockText(state: state)
                    .font(.caption.weight(.bold))
            }
        }
        .foregroundStyle(RunActivityStyle.accent)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: 52, alignment: .trailing)
        .sessionActivityDark()
    }
}

/// La Dynamic Island minimale : l'icône de la course, de pause ou d'interruption.
struct RunMinimalView: View {
    let state: RunActivityModel

    var body: some View {
        Image(systemName: state.statusSymbol ?? "figure.run")
            .foregroundStyle(RunActivityStyle.accent)
            .accessibilityLabel(state.spokenLabel)
            .sessionActivityDark()
    }
}
