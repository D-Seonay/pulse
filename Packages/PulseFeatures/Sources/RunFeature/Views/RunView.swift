import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The run in progress (spec V2a §4.3): the goal, the big time, the distance, the current kilometre's pace and the average, what
/// is left of the goal, the heart rate when the workout has one, then « Terminer » and « Pause ». Voice announcements switch from
/// the top bar. No live map. « Terminer » asks for confirmation, reachable from the keyboard and VoiceOver.
struct RunView: View {
    let model: RunModel
    @State private var confirmsFinish = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let snapshot = model.snapshot {
                content(snapshot)
            } else {
                ProgressView()
                    .accessibilityLabel(String(localized: "Reprise de la course", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(String(localized: "Course", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    model.minimize()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .accessibilityLabel(String(localized: "Réduire la course", bundle: .module))
                .accessibilityHint(String(localized: "La course continue en arrière-plan", bundle: .module))
                .accessibilityIdentifier(RunIdentifiers.minimizeButton)
            }
            ToolbarItem(placement: .primaryAction) {
                RunAnnouncesButton(model: model)
            }
        }
        .pulseScreenBackground(aura: 0.5)
        .pulseAnnounceError(model.errorMessage)
        .onChange(of: model.snapshot?.distanceMeters) { previous, current in
            // A km pass is said to VoiceOver without cutting off the speech in progress, only without voice announcements.
            if let text = model.kilometerAnnouncement(from: previous, to: current) { PulseAnnouncement.post(text, priority: .low) }
        }
        .onChange(of: model.snapshot?.interval.map { $0.spans.count * 2 + ($0.isFinished ? 1 : 0) }) { previous, current in
            // The block change is said to VoiceOver, only without voice announcements.
            if previous != nil, previous != current, let text = model.intervalAnnouncement() { PulseAnnouncement.post(text) }
        }
        .onChange(of: model.snapshot?.signalLost) { previous, current in
            // The signal lost mid-run, then found again, is said to VoiceOver once per change.
            if let text = RunText.signalAnnouncement(from: previous, to: current) { PulseAnnouncement.post(text) }
        }
        .onChange(of: model.snapshot?.positionUnavailable) { previous, current in
            if let text = RunText.positionAnnouncement(from: previous, to: current) { PulseAnnouncement.post(text) }
        }
        .task {
            // The first block of guided intervals is said at the start, like by the voice, only without voice announcements.
            if let text = model.takeStartAnnouncement() { PulseAnnouncement.post(text) }
        }
        .confirmationDialog(String(localized: "Terminer la course ?", bundle: .module), isPresented: $confirmsFinish,
                            titleVisibility: .visible) {
            Button(String(localized: "Terminer", bundle: .module)) { Task { await model.finish() } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        }
    }

    private func content(_ snapshot: RunSnapshot) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                header(snapshot)
                if let progress = snapshot.interval {
                    RunIntervalCard(snapshot: snapshot, progress: progress) { index in
                        Task { await model.skipIntervalBlock(index: index) }
                    }
                }
                RunLiveMetrics(snapshot: snapshot)
                notices(snapshot)
                RunErrorLine(message: model.errorMessage)
            }
            .padding(PulseMetrics.spacing)
        }
        .runActionBar(opaque: true) { buttons(snapshot) }
    }

    // MARK: Header

    private func header(_ snapshot: RunSnapshot) -> some View {
        VStack(spacing: 4) {
            Text(RunText.goalLine(snapshot.launch))
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
                .multilineTextAlignment(.center)
                .accessibilityLabel(Self.goalSpoken(snapshot.launch))
                .accessibilityAddTraits(.isHeader)
            if let note = snapshot.launch.adjustmentNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .multilineTextAlignment(.center)
            }
            if snapshot.isPaused {
                Text(String(localized: "En pause", bundle: .module))
                    .pulseEyebrow(PulsePalette.text)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// « Footing facile, Objectif : 30 minutes ».
    static func goalSpoken(_ launch: RunLaunch) -> String {
        guard let goal = RunText.goalSpoken(launch) else { return launch.title }
        return "\(launch.title), \(goal)"
    }

    @ViewBuilder
    private func notices(_ snapshot: RunSnapshot) -> some View {
        if let notice = model.locationNotice {
            RunNoticeLine(text: notice, systemImage: "location.slash")
        } else if let notice = model.approximateNotice {
            RunApproximateLocationNotice(text: notice)
        } else if snapshot.positionUnavailable {
            // Tracking could not restart: nothing promises that distance will come back.
            RunNoticeLine(text: RunText.positionUnavailable, systemImage: "location.slash")
        } else if snapshot.signalLost {
            // The signal received then lost: distance no longer advances, the screen says so instead of staying on « Prêt ».
            RunNoticeLine(text: RunText.signalLost, systemImage: "location.slash")
        } else if snapshot.gps != .ready {
            RunNoticeLine(text: RunText.gpsStatus(snapshot.gps), systemImage: "location")
        }
    }

    // MARK: Pause and Finish

    /// Side by side, « Pause » (the filled one, under the thumb) on the right; stacked at accessibility text sizes, « Pause » on
    /// top. « Terminer » stays a step back: ending a run by mistake costs more than pausing it.
    private func buttons(_ snapshot: RunSnapshot) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    pauseButton(snapshot)
                    finishButton
                }
            } else {
                HStack(spacing: 12) {
                    finishButton
                    pauseButton(snapshot)
                }
            }
        }
        .disabled(model.isBusy)
    }

    private func pauseButton(_ snapshot: RunSnapshot) -> some View {
        Button {
            Task { snapshot.isPaused ? await model.resume() : await model.pause() }
        } label: {
            Text(snapshot.isPaused ? String(localized: "Reprendre", bundle: .module) : String(localized: "Pause", bundle: .module))
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityLabel(snapshot.isPaused ? String(localized: "Reprendre la course", bundle: .module)
                            : String(localized: "Mettre la course en pause", bundle: .module))
        .accessibilityIdentifier(RunIdentifiers.pauseButton)
    }

    private var finishButton: some View {
        Button {
            confirmsFinish = true
        } label: {
            Text(String(localized: "Terminer", bundle: .module))
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityLabel(String(localized: "Terminer la course", bundle: .module))
        .accessibilityIdentifier(RunIdentifiers.finishButton)
    }
}

/// Voice announcements during the run, as one speaker button in the top bar instead of a card in the middle of the screen.
struct RunAnnouncesButton: View {
    @Bindable var model: RunModel

    var body: some View {
        Button {
            model.announcesKilometres.toggle()
        } label: {
            Image(systemName: model.announcesKilometres ? "speaker.wave.2.fill" : "speaker.slash")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(String(localized: "Annonces vocales", bundle: .module))
        .accessibilityValue(model.announcesKilometres ? String(localized: "Activées", bundle: .module)
                            : String(localized: "Coupées", bundle: .module))
        .accessibilityHint(String(localized: "Distance, temps et allure à chaque kilomètre", bundle: .module))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier(RunIdentifiers.announcesToggle)
    }
}

#if DEBUG
#Preview("Run in progress") {
    @Previewable @State var coordinator = RunPreviewSupport.runningCoordinator()
    RunFlowView(model: coordinator.model())
}

#Preview("Run paused") {
    @Previewable @State var coordinator = RunPreviewSupport.runningCoordinator(paused: true)
    RunFlowView(model: coordinator.model())
}

#Preview("Location denied") {
    @Previewable @State var coordinator = RunPreviewSupport.runningCoordinator(locationDenied: true)
    RunFlowView(model: coordinator.model())
}

#Preview("Run, accessibility 3") {
    @Previewable @State var coordinator = RunPreviewSupport.runningCoordinator()
    RunFlowView(model: coordinator.model())
        .dynamicTypeSize(.accessibility3)
}
#endif
