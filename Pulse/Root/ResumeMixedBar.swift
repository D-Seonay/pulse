import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The « Reprendre » banner of the mixed day at the top of the tabs, when the session is going without being on screen
/// (reduced screen, relaunch): its title, the current step with its rank, the total time (frozen on pause) and « Reprendre »,
/// which reopens the running screen. Like the run's banner. It reads the tabs' coordinator, which alone follows the service.
struct ResumeMixedBar: View {
    /// What the UI tests tap to reopen the mixed day.
    static let resumeIdentifier = "mixed.resume"
    static let barIdentifier = "mixed.resumeBar"

    let snapshot: MixedSnapshot
    /// The bundled exercises, for the step's localized name.
    let content: ContentLibrary
    let onResume: () -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                TimelineView(.periodic(from: snapshot.draft.startedAt, by: 1)) { context in
                    let total = MixedTimeline.progress(of: snapshot.draft, at: context.date).totalSeconds
                    summary(seconds: Int(max(0, total).rounded(.down)))
                }
                Button(String(localized: "Reprendre"), action: onResume)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityLabel(String(localized: "Reprendre la séance Hyrox"))
                    .accessibilityIdentifier(Self.resumeIdentifier)
            }
        }
        .accessibilityIdentifier(Self.barIdentifier)
    }

    private func summary(seconds: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(status)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
            Text(snapshot.draft.title)
                .font(.headline)
            Text(detail(seconds: seconds))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(PulsePalette.text2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(seconds: seconds))
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var isPaused: Bool {
        snapshot.draft.pauses.last.map { $0.end == nil } ?? false
    }

    /// « Séance Hyrox en cours », « Séance Hyrox en pause ».
    private var status: String {
        isPaused ? String(localized: "Séance Hyrox en pause") : String(localized: "Séance Hyrox en cours")
    }

    /// The index of the step under way in the whole sequence; `nil` once every step is done.
    private var stepIndex: Int? {
        guard let index = snapshot.progress.currentIndex, snapshot.draft.circuit.sequence.indices.contains(index) else { return nil }
        return index
    }

    /// « Course », « SkiErg »: the localized name of the step's exercise; its identifier if the catalog does not know it.
    private func stepName(at index: Int) -> String {
        let exerciseID = snapshot.draft.circuit.sequence[index].step.exerciseID
        return content.exercise(id: exerciseID)?.name.localized ?? exerciseID
    }

    /// « SkiErg · 3/16 · 24:13 », or the time alone once every step is done.
    private func detail(seconds: Int) -> String {
        let time = Self.clock(seconds: seconds)
        guard let index = stepIndex else { return time }
        return "\(stepName(at: index)) · \(index + 1)/\(snapshot.draft.circuit.sequence.count) · \(time)"
    }

    /// « Séance Hyrox en cours, Hyrox jour 1, SkiErg, étape 3 sur 16, 24 minutes 13 ».
    private func spoken(seconds: Int) -> String {
        var parts = [status, snapshot.draft.title]
        if let index = stepIndex {
            let count = snapshot.draft.circuit.sequence.count
            parts.append(stepName(at: index))
            parts.append(String(localized: "étape \(index + 1) sur \(count)"))
        }
        parts.append(PulseSpoken.duration(seconds: seconds))
        return parts.joined(separator: ", ")
    }

    /// 754 → « 12:34 », 3_723 → « 1:02:03 ».
    static func clock(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        let paddedRest = rest < 10 ? "0\(rest)" : "\(rest)"
        guard hours > 0 else { return "\(minutes):\(paddedRest)" }
        return "\(hours):\(minutes < 10 ? "0" : "")\(minutes):\(paddedRest)"
    }
}

#if DEBUG
extension ResumeMixedBar {
    /// A circuit of two rounds of run and SkiErg, on its third step for 14 minutes.
    static func previewSnapshot(paused: Bool = false) -> MixedSnapshot {
        let start = Date(timeIntervalSinceNow: -840)
        let circuit = MixedCircuit(rounds: 2, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                      MixedStep(exerciseID: "ski-erg", target: .meters(1_000))])
        let draft = MixedDraft(sessionID: UUID(), title: "Hyrox", circuit: circuit, startedAt: start,
                               pauses: paused ? [RunPause(start: Date(timeIntervalSinceNow: -60))] : [], stepEnds: [300, 560],
                               updatedAt: .now)
        return MixedSnapshot(draft: draft, progress: MixedTimeline.progress(of: draft, at: .now), canUndo: false)
    }
}

#Preview("Resume the mixed day") {
    ResumeMixedBar(snapshot: ResumeMixedBar.previewSnapshot(), content: .bundled, onResume: {})
        .padding()
        .background(PulsePalette.background)
}

#Preview("Resume the mixed day, paused, accessibility 3") {
    ResumeMixedBar(snapshot: ResumeMixedBar.previewSnapshot(paused: true), content: .bundled, onResume: {})
        .padding()
        .background(PulsePalette.background)
        .dynamicTypeSize(.accessibility3)
}
#endif
