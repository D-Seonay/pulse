import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The mixed day in progress, read out of breath and at a glance: the total time in large type, the round, the current step
/// (name, target, load, its own time) and « Ensuite : … ». Under the thumb, the full-width « Étape suivante » (« Terminer » on
/// the last step), the « Annuler » chip above it while a tap can be taken back, and a small pause button. « Arrêter » sits
/// in the top bar, behind a confirmation. After the last step, the total stops and reads « Terminé » until the session is
/// saved, a few seconds later.
struct MixedRunningView: View {
    let model: MixedModel
    @State private var confirmsStop = false

    var body: some View {
        Group {
            if let snapshot = model.snapshot {
                content(snapshot)
            } else {
                ProgressView()
                    .accessibilityLabel(String(localized: "Reprise de la séance", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(String(localized: "Séance Hyrox", bundle: .module))
        .pulseInlineTitle()
        .toolbar { toolbar }
        .pulseScreenBackground(aura: 0.5)
        .pulseAnnounceError(model.errorMessage)
        .confirmationDialog(String(localized: "Arrêter la séance ?", bundle: .module), isPresented: $confirmsStop,
                            titleVisibility: .visible) {
            Button(String(localized: "Enregistrer", bundle: .module)) { Task { await model.stop(saving: true) } }
            Button(String(localized: "Supprimer", bundle: .module), role: .destructive) { Task { await model.stop(saving: false) } }
            Button(String(localized: "Continuer", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "Enregistrer garde les étapes faites. Supprimer n'enregistre rien.", bundle: .module))
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                Task { await model.minimize() }
            } label: {
                Image(systemName: "chevron.down")
            }
            .accessibilityLabel(String(localized: "Réduire la séance", bundle: .module))
            .accessibilityHint(String(localized: "La séance continue en arrière-plan", bundle: .module))
            .accessibilityIdentifier(MixedIdentifiers.minimizeButton)
        }
        ToolbarItem(placement: .primaryAction) {
            Button(String(localized: "Arrêter", bundle: .module)) { confirmsStop = true }
                .disabled(model.isBusy)
                .accessibilityIdentifier(MixedIdentifiers.stopButton)
        }
    }

    private func content(_ snapshot: MixedSnapshot) -> some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let progress = MixedTimeline.progress(of: snapshot.draft, at: context.date)
                VStack(spacing: PulseSpacing.xl) {
                    MixedTotalBlock(model: model, totalSeconds: progress.totalSeconds)
                    if let position = model.currentPosition {
                        MixedCurrentStepCard(model: model, position: position, stepSeconds: progress.currentStepSeconds)
                    }
                    MixedErrorLine(message: model.errorMessage)
                }
                .padding(PulseMetrics.spacing)
            }
        }
        .mixedActionBar(opaque: true) { MixedRunningControls(model: model) }
    }
}

/// « Tour 3/8 », the total in large type and « En pause ».
private struct MixedTotalBlock: View {
    let model: MixedModel
    let totalSeconds: Double

    var body: some View {
        VStack(spacing: PulseSpacing.xs) {
            if let progress = model.progressText {
                Text(progress)
                    .pulseEyebrow(PulsePalette.text2)
            }
            Text(MixedScreenText.clock(seconds: totalSeconds))
                .font(PulseFont.value(size: 72, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(String(localized: "Temps total", bundle: .module))
                .accessibilityValue(MixedScreenText.spokenClock(seconds: totalSeconds))
            if model.isPaused {
                Text(String(localized: "En pause", bundle: .module))
                    .pulseEyebrow(PulsePalette.text)
            } else if model.isFinishing {
                Text(String(localized: "Terminé", bundle: .module))
                    .pulseEyebrow(PulsePalette.text)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The current step: its name, target and load, its own time, then « Ensuite : … ».
private struct MixedCurrentStepCard: View {
    let model: MixedModel
    let position: MixedStepPosition
    let stepSeconds: Double

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.md) {
            ObsidianCard {
                HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
                    VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                        Text(model.stepName(position.step))
                            .font(PulseFont.title(.title))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(MixedText.detail(position.step))
                            .font(PulseFont.value(.title3))
                            .foregroundStyle(PulsePalette.text2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(MixedScreenText.clock(seconds: stepSeconds))
                        .font(PulseFont.value(.title, weight: .semibold).monospacedDigit())
                        .accessibilityLabel(String(localized: "Temps de l'étape", bundle: .module))
                        .accessibilityValue(MixedScreenText.spokenClock(seconds: stepSeconds))
                }
            }
            if let next = model.nextText {
                Text(next)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
